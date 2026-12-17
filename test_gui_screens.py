# Navigation between the three screens, driven through the real widgets. The form tests
# next door cover the pure functions; only a live window can catch a screen that reads
# another screen's destroyed widgets.

import pytest

tk = pytest.importorskip("tkinter")
from tkinter import ttk

import gui
import gui_style as S


@pytest.fixture
def window():
    try:
        root = tk.Tk()
    except tk.TclError:                      # no display
        pytest.skip("no display")
    S.theme(root)
    w = gui.Window(root)
    yield w
    root.destroy()


def fill(window, drug, dose):
    window.rows[drug]["dose"].delete(0, "end")
    window.rows[drug]["dose"].insert(0, dose)


def advance(window, drug="sertraline"):
    """Screen 1 -> 2 -> ticked -> results, the way the buttons do it."""
    window.advance()
    window.proposed_vars[drug].set(True)
    window.calculate()


def test_back_from_the_results_screen_redraws_prescribe(window):
    fill(window, "sertraline", "30")
    advance(window)
    window.show_prescribe()                  # the Back button's command
    assert "sertraline" in window.proposed_vars


def test_back_from_prescribe_keeps_what_was_typed(window):
    fill(window, "sertraline", "30")
    fill(window, "citalopram", "10")
    window.advance()
    window.show_existing()                   # the Back button's command
    assert window.rows["sertraline"]["dose"].get() == "30"
    assert window.rows["citalopram"]["dose"].get() == "10"


def test_back_from_prescribe_keeps_a_present_only_tick(window):
    window.rows["phenelzine"]["present"].set(True)
    window.advance()
    window.show_existing()
    assert window.rows["phenelzine"]["present"].get() is True


def test_back_from_prescribe_keeps_phenotypes_and_signs(window):
    window.phenotype_vars["cyp2c19"].set("Poor")      # what the combobox offers
    window.sign_vars["tremor"].set(True)
    window.advance()
    window.show_existing()
    assert window.phenotype_vars["cyp2c19"].get() == "Poor"
    assert window.sign_vars["tremor"].get() is True


def test_back_from_the_results_screen_keeps_the_ticks(window):
    fill(window, "sertraline", "30")
    advance(window)
    window.show_prescribe()
    assert window.proposed_vars["sertraline"].get() is True


def test_recalculating_after_going_back_gives_the_same_answer(window):
    fill(window, "sertraline", "30")
    advance(window)
    first = window.results
    window.show_prescribe()
    window.calculate()
    assert window.results == first


def test_an_invalid_dose_keeps_you_on_the_existing_screen(window):
    fill(window, "sertraline", "abc")
    window.advance()
    assert "Sertraline" in window.shell.status.cget("text")
    assert window.rows["sertraline"]["dose"].get() == "abc"


def press(window, text):
    """Click the footer button with this label, the way a user does."""
    for child in window.shell.footer.winfo_children():
        if isinstance(child, ttk.Button) and child.cget("text") == text:
            child.invoke()
            return
    raise AssertionError(f"no {text!r} button on this screen")


def test_the_buttons_themselves_walk_the_three_screens(window):
    """The wiring, not the methods: Next must capture before it draws."""
    fill(window, "sertraline", "30")
    press(window, "Next  >")
    window.proposed_vars["sertraline"].set(True)
    press(window, "Calculate")
    assert window.results[0]["verdict"] == "feasible"
    press(window, "<  Back")                 # results -> prescribe
    assert window.proposed_vars["sertraline"].get() is True
    press(window, "<  Back")                 # prescribe -> existing
    assert window.rows["sertraline"]["dose"].get() == "30"
    press(window, "Next  >")                 # and forward again
    assert "sertraline" in window.proposed_vars


def test_a_tick_survives_a_round_trip_through_screen_one(window):
    """Back then Next, with no calculation in between: the tick is the user's, not a
    by-product of having calculated once."""
    fill(window, "sertraline", "30")
    press(window, "Next  >")
    window.proposed_vars["sertraline"].set(True)
    press(window, "<  Back")
    press(window, "Next  >")
    assert window.proposed_vars["sertraline"].get() is True


def heading_texts(window):
    out = []
    def walk(w):
        for c in w.winfo_children():
            try:
                if c.cget("text"):
                    out.append(str(c.cget("text")))
            except Exception:
                pass
            walk(c)
    walk(window.shell.area)
    return out


def test_screen_one_names_its_three_sections(window):
    texts = heading_texts(window)
    for section in ("Currently present drugs", "Genetics", "Clinical signs"):
        assert section in texts, section
    assert window.shell.title.cget("text") == "Patient current status"


def test_screen_one_capitalises_its_column_headers_and_signs(window):
    texts = heading_texts(window)
    for header in ("Drug", "Dose mg/day", "Spontaneous clonus"):
        assert header in texts, header


def test_a_capitalised_phenotype_still_reaches_prolog_in_atom_form(window):
    """The combobox shows Poor; clpr needs the atom poor."""
    window.phenotype_vars["cyp2c19"].set("Poor")
    window.advance()
    assert window._read_phenotypes() == {"cyp2c19": "poor"}


def test_screen_one_capitalises_the_present_box(window):
    assert "Present" in heading_texts(window)


def test_the_drug_table_carries_no_provenance_column(window):
    """The notes belong with the answer, not beside every empty row."""
    texts = " ".join(heading_texts(window))
    for note in ("taken to block MAO", "taken to have no effect",
                 "blocks about three quarters"):
        assert note not in texts, note


def test_the_blank_row_hint_sits_with_the_drug_table(window):
    """It is an instruction about the table, so it belongs inside it, not in a subtitle
    sitting above a screen that has three sections."""
    hint = "Leave a row blank if the patient is not taking it"
    assert hint in heading_texts(window)
    assert hint not in window.shell.subtitle.cget("text")


def test_the_genetics_section_is_called_genetics(window):
    texts = heading_texts(window)
    assert "Genetics" in texts and "Patient genetics" not in texts


def test_a_screen_without_a_subtitle_leaves_no_blank_line(window):
    window.root.update()
    assert not window.shell.subtitle.winfo_ismapped()      # screen 1
    window.advance()
    window.root.update()
    assert not window.shell.subtitle.winfo_ismapped()      # screen 2
    window.calculate()
    window.root.update()
    assert window.shell.subtitle.winfo_ismapped()          # the results screen has one


def test_the_drug_table_asks_only_for_a_dose(window):
    """A course-so-far column collected a number the chain never reads: the adaptation
    factor runs on one clock, for the course being asked about, not per drug."""
    texts = heading_texts(window)
    assert "Dose mg/day" in texts
    assert "Course days" not in texts
    assert set(window.rows["sertraline"]) == {"dose"}
