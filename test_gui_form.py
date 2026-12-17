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
    assert regimen == [] and len(errors) == 1 and "sertraline" in errors[0]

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
        "notes": ["binding constraint: adaptation (rho <= 2.36)"]})
    text = "\n".join(lines)
    assert "Sertraline" in text and "Feasible" in text
    assert "262.7" in text and "36.4" in text
    assert "label" in text.lower()

def test_cannot_assess_names_the_agent_and_the_span():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "cannot_assess",
        "reason": "bracket(pindolol,autoreceptor,2.78)",
        "frontier": [], "notes": []})
    text = "\n".join(lines)
    assert "Pindolol" in text and "2.78" in text and "1.75" in text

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
    assert "breaks a ceiling" in a
    assert "Tramadol" in b and "not representable" in b


def test_label_warning_appears_once_not_twice():
    lines = gui.format_result({
        "drug": "citalopram", "verdict": "feasible", "reason": None,
        "frontier": [{"course": 7, "mg_per_day": 41.8, "flag": "beyond_label"}],
        "notes": ["binding constraint at the chronic end: adaptation (rho =< 2.36)"]})
    text = "\n".join(lines)
    assert text.count("Above the label") == 1


def test_binding_constraint_reaches_the_reader():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None,
        "frontier": [{"course": "chronic", "mg_per_day": 36.3, "flag": "ok"}],
        "notes": ["binding constraint at the chronic end: adaptation (rho =< 2.36)"]})
    assert any("adaptation" in line for line in lines)


def test_unbounded_bracket_renders_without_crashing():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "cannot_assess",
        "reason": "bracket(mdma,releaser,unbounded)",
        "frontier": [], "notes": []})
    text = "\n".join(lines)
    assert "MDMA" in text and "releaser" in text
    assert "no safe dose at all" in text or "unbounded" in text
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
    assert lines[0].startswith("Venlafaxine XR  -  Feasible")


def test_reason_names_the_bracketed_agent_and_axis_readably():
    text = gui._reason("bracket(mdma,releaser,unbounded)")
    assert text.startswith("MDMA is unmeasured at the releaser axis")


def test_reason_names_an_unknown_drug_readably():
    assert gui._reason("unknown_drug(st_johns_wort)").startswith("St John's wort is not")


def test_label_does_not_mistake_a_drug_for_an_enzyme():
    """cyproheptadine starts with the same three letters as the CYP enzymes."""
    assert gui.label("cyproheptadine") == "Cyproheptadine"


def test_an_axis_name_stays_lower_case_inside_a_sentence():
    """label/1 capitalises for a heading; an axis is a word in a sentence."""
    text = gui._reason("bracket(pindolol,autoreceptor,2.78)")
    assert "the autoreceptor axis" in text


def test_a_note_from_prolog_is_capitalised():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None,
        "frontier": [{"course": "chronic", "mg_per_day": 36.3, "flag": "ok"}],
        "notes": ["assumed absent; no effect modelled"]})
    assert "    Assumed absent; no effect modelled" in lines


def test_a_note_starting_with_an_initialism_or_a_figure_is_left_alone():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None, "frontier": [],
        "notes": ["MAO inhibition assumed near-complete", "74% MAO-A occupancy"]})
    assert "    MAO inhibition assumed near-complete" in lines
    assert "    74% MAO-A occupancy" in lines


def test_the_label_footnote_says_what_it_means_without_naming_a_constant():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None, "notes": [],
        "frontier": [{"course": 7, "mg_per_day": 223.5, "flag": "beyond_label"}]})
    footnote = next(line for line in lines if line.strip().startswith("*"))
    assert "k_i" not in footnote
    assert "extrapolation" in footnote and "label" in footnote
