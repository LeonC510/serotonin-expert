import re
import gui

def test_blank_row_is_not_taken():
    regimen, errors = gui.parse_regimen({"sertraline": {"dose": "", "course": ""}}, {})
    assert regimen == [] and errors == []

def test_dose_without_course_is_included():
    regimen, errors = gui.parse_regimen({"sertraline": {"dose": "50", "course": ""}}, {})
    assert regimen == [("dose", "sertraline", 50.0)] and errors == []

def test_course_without_dose_is_not_taken():
    regimen, errors = gui.parse_regimen({"sertraline": {"dose": "", "course": "60"}}, {})
    assert regimen == [] and errors == []

def test_non_numeric_dose_is_an_error():
    regimen, errors = gui.parse_regimen({"sertraline": {"dose": "fifty", "course": ""}}, {})
    assert regimen == [] and len(errors) == 1 and "Sertraline" in errors[0]

def test_negative_and_zero_doses_are_errors():
    for bad in ("-10", "0"):
        _, errors = gui.parse_regimen({"sertraline": {"dose": bad, "course": ""}}, {})
        assert len(errors) == 1

def test_present_only_drug_uses_its_checkbox():
    regimen, errors = gui.parse_regimen({"phenelzine": {"present": True}}, {})
    assert regimen == [("present", "phenelzine")] and errors == []

def test_unticked_present_only_drug_is_absent():
    regimen, _ = gui.parse_regimen({"phenelzine": {"present": False}}, {})
    assert regimen == []

def test_normal_phenotypes_are_dropped():
    regimen, _ = gui.parse_regimen({}, {"cyp2d6": "normal", "cyp2c19": "poor"})
    assert regimen == []       # phenotypes travel separately, not in the regimen
def test_feasible_block_shows_the_frontier_and_flags_the_label():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None,
        "frontier": [{"course": 7, "mg_per_day": 262.7, "flag": "beyond_label"},
                     {"course": "chronic", "mg_per_day": 36.4, "flag": "ok"}],
        "notes": [{"drug": None, "text": "over a long course the limit comes from "
                                         "how far the body can adapt"}]})
    text = "\n".join(lines)
    assert "Sertraline" in text and "Dose found" in text
    assert "262.7" in text and "36.4" in text
    assert "label" in text.lower()

def test_cannot_assess_names_the_agent_and_the_span():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "cannot_assess",
        "reason": "bracket(pindolol,autoreceptor,2.78)",
        "frontier": [], "notes": []})
    text = "\n".join(lines)
    assert "Pindolol" in text and "2.78" in text

def test_gated_block_computes_no_dose():
    lines = gui.format_result({"drug": "sertraline", "verdict": "gated",
                               "reason": None, "frontier": [], "notes": []})
    assert not any(ch.isdigit() for ch in " ".join(lines))

def test_no_safe_dose_is_not_cannot_assess():
    a = " ".join(gui.format_result({"drug": "sertraline", "verdict": "no_safe_dose",
                                    "reason": None, "frontier": [], "notes": []}))
    b = " ".join(gui.format_result({"drug": "sertraline", "verdict": "cannot_assess",
                                    "reason": "unknown_drug(tramadol)",
                                    "frontier": [], "notes": []}))
    assert a != b
    # and each says why, since "no safe dose" and "cannot assess" are the two the
    # specification insists must never be merged
    assert "pass a safety limit" in a
    assert "Tramadol" in b and "no data for it" in b


def test_label_warning_appears_once_not_twice():
    lines = gui.format_result({
        "drug": "citalopram", "verdict": "feasible", "reason": None,
        "frontier": [{"course": 7, "mg_per_day": 41.8, "flag": "beyond_label"}],
        "notes": [{"drug": None, "text": "over a long course the limit comes from "
                                         "how far the body can adapt"}]})
    text = "\n".join(lines)
    assert text.count("Above the label") == 1


def test_binding_constraint_reaches_the_reader():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None,
        "frontier": [{"course": "chronic", "mg_per_day": 36.3, "flag": "ok"}],
        "notes": [{"drug": None, "text": "over a long course the limit comes from "
                                         "how far the body can adapt"}]})
    assert any("adapt" in line for line in lines)


def test_unbounded_bracket_renders_without_crashing():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "cannot_assess",
        "reason": "bracket(mdma,releaser,unbounded)",
        "frontier": [], "notes": []})
    text = "\n".join(lines)
    assert "MDMA" in text and "releases serotonin" in text
    assert "no dose at all would be safe" in text
    assert "Inf" not in text


# --- readable names --------------------------------------------------------------------
# Prolog atoms must be lower_snake_case; that is syntax, not how a drug is written.

def test_label_expands_underscores():
    assert gui.label("methylene_blue") == "Methylene blue"


def test_label_keeps_the_written_form_of_irregular_names():
    assert gui.label("venlafaxine_xr") == "Venlafaxine XR"
    assert gui.label("st_johns_wort") == "St John's wort"
    assert gui.label("mdma") == "MDMA"


def test_label_capitalises_cyp_enzymes():
    assert [gui.label(p) for p in gui.PHENOTYPES] == ["CYP2D6", "CYP2C19", "CYP2B6"]


def test_label_capitalises_an_ordinary_generic_name():
    assert gui.label("sertraline") == "Sertraline"


def test_results_block_names_the_drug_readably():
    lines = gui.format_result({
        "drug": "venlafaxine_xr", "verdict": "feasible", "reason": None, "notes": [],
        "frontier": [{"course": "chronic", "mg_per_day": 12.0, "flag": "ok"}]})
    assert lines[0].startswith("Venlafaxine XR  -  Dose found")


def test_reason_names_the_bracketed_agent_and_axis_readably():
    text = gui._reason("bracket(mdma,releaser,unbounded)")
    assert text.startswith("MDMA releases serotonin by an amount no one has measured")


def test_reason_names_an_unknown_drug_readably():
    assert gui._reason("unknown_drug(st_johns_wort)").startswith("St John's wort is listed")


def test_label_does_not_mistake_a_drug_for_an_enzyme():
    """cyproheptadine starts with the same three letters as the CYP enzymes."""
    assert gui.label("cyproheptadine") == "Cyproheptadine"


def test_an_effect_reads_as_a_verb_phrase_inside_a_sentence():
    """label/1 capitalises for a heading; the effect is a clause in a sentence."""
    text = gui._reason("bracket(pindolol,autoreceptor,2.78)")
    assert text.startswith("Pindolol blocks serotonin autoreceptors")


def test_a_note_about_the_answer_is_capitalised_and_stands_alone():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None, "frontier": [],
        "notes": [{"drug": None, "text": "this assumes none of the other drugs you "
                                         "ticked are given"}]})
    assert "    This assumes none of the other drugs you ticked are given" in lines


def test_a_note_about_a_drug_is_prefixed_with_the_drug(): 
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None, "frontier": [],
        "notes": [{"drug": "st_johns_wort", "text": "blocks so little MAO that it "
                                                    "barely changes the answer"},
                  {"drug": "phenelzine", "text": "taken to block MAO almost completely"}]})
    assert "    St John's wort: blocks so little MAO that it barely changes the answer" in lines
    assert "    Phenelzine: taken to block MAO almost completely" in lines


def test_the_label_footnote_says_what_it_means_without_naming_a_constant():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None, "notes": [],
        "frontier": [{"course": 7, "mg_per_day": 223.5, "flag": "beyond_label"}]})
    footnote = next(line for line in lines if line.strip().startswith("*"))
    assert "k_i" not in footnote
    assert "extrapolation" in footnote and "label" in footnote


# --- nothing the reader cannot use ------------------------------------------------------
# Model internals and provenance are for the report, not the window. One guard over every
# rendered line beats remembering it per string.
JARGON = [r"rho", r"k_i", r"axis", r"bracket\w*", r"occupancy", r"unparameterised",
          r"efflux", r"representable", r"mapping", r"validity", r"sourced", r"et al",
          r"feasible", r"agonist", r"SERT", r"5-HT\w*", r"ceilings?", r"regimens?",
          r"parameter\w*"]


def jargon_in(lines):
    """Whole words only: Sertraline is not the SERT axis."""
    text = "\n".join(lines)
    return [w for w in JARGON if re.search(rf"\b{w}\b", text, re.IGNORECASE)]


def test_no_rendered_line_uses_model_jargon():
    blocks = [
        {"drug": "sertraline", "verdict": "feasible", "reason": None,
         "frontier": [{"course": 7, "mg_per_day": 223.5, "flag": "beyond_label"},
                      {"course": "chronic", "mg_per_day": 36.3, "flag": "ok"}],
         "notes": [{"drug": "phenelzine", "text": "taken to block MAO almost completely"}]},
        {"drug": "sertraline", "verdict": "no_safe_dose", "reason": None,
         "frontier": [], "notes": []},
        {"drug": "sertraline", "verdict": "gated", "reason": None,
         "frontier": [], "notes": []},
        {"drug": "sertraline", "verdict": "cannot_assess", "frontier": [], "notes": [],
         "reason": "bracket(pindolol,autoreceptor,2.78)"},
        {"drug": "sertraline", "verdict": "cannot_assess", "frontier": [], "notes": [],
         "reason": "bracket(mdma,releaser,unbounded)"},
        {"drug": "sertraline", "verdict": "cannot_assess", "frontier": [], "notes": [],
         "reason": "unknown_drug(tramadol)"},
        {"drug": "citalopram", "verdict": "cannot_assess", "frontier": [], "notes": [],
         "reason": "beyond_validity"},
    ]
    for block in blocks:
        found = jargon_in(gui.format_result(block))
        assert not found, f"{block['verdict']}/{block['reason']}: {found}"


def test_a_bad_dose_names_the_drug_as_it_is_written():
    _, errors = gui.parse_regimen({"venlafaxine_xr": {"dose": "abc", "course": ""}}, {})
    assert errors == ["Venlafaxine XR: dose must be a number, not 'abc'"]
