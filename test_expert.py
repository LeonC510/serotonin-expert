import pytest
from expert import ExpertSystem

@pytest.fixture(scope="module")
def expert():
    e = ExpertSystem()
    e.load()
    return e

def test_roster_lists_every_drug(expert):
    names = {d["drug"] for d in expert.roster()}
    assert {"sertraline", "phenelzine", "pindolol", "tramadol"} <= names
    assert sum(1 for d in expert.roster() if d["status"] == "dosable") == 5

def test_feasible_frontier(expert):
    [r] = expert.assess([], {}, [], ["sertraline"])
    assert r["verdict"] == "feasible"
    assert len(r["frontier"]) == 5
    chronic = next(p for p in r["frontier"] if p["course"] == "chronic")
    assert 30 < chronic["mg_per_day"] < 45

def test_gate(expert):
    [r] = expert.assess([], {}, ["spontaneous_clonus"], ["sertraline"])
    assert r["verdict"] == "gated" and r["frontier"] == []

def test_cannot_assess_carries_its_reason(expert):
    [r] = expert.assess([("present", "tramadol")], {}, [], ["sertraline"])
    assert r["verdict"] == "cannot_assess"
    assert "tramadol" in r["reason"]

def test_existing_dose_tightens_the_ceiling(expert):
    [a] = expert.assess([("present", "phenelzine")], {}, [], ["sertraline"])
    [b] = expert.assess([], {}, [], ["sertraline"])
    assert _chronic(a) < _chronic(b)

def test_phenotype_is_passed_through(expert):
    [a] = expert.assess([], {"cyp2c19": "poor"}, [], ["citalopram"])
    [b] = expert.assess([], {}, [], ["citalopram"])
    assert _chronic(a) == pytest.approx(_chronic(b) / 2, rel=0.05)

def test_nothing_proposed(expert):
    assert expert.assess([], {}, [], []) == []

def _chronic(result):
    return next(p["mg_per_day"] for p in result["frontier"] if p["course"] == "chronic")
