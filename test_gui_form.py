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
