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
    window.phenotype_vars["cyp2c19"].set("poor")
    window.sign_vars["tremor"].set(True)
    window.advance()
    window.show_existing()
    assert window.phenotype_vars["cyp2c19"].get() == "poor"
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
    assert "sertraline" in window.shell.status.cget("text")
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
