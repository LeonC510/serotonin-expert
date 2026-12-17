# Serotonin expert system

Given a patient's existing serotonergic regimen, this program computes the maximum safe dose of
each proposed drug — as a frontier over course lengths — or proves that no safe dose exists. The
whole calculation lives in SWI-Prolog's `library(clpr)`: an unsatisfiable constraint store *is*
the contraindication. Python does nothing but draw the window.

## Running it

```
uv run python main.py                               # the GUI
swipl -g run_tests -t halt test_<module>.pl         # one Prolog suite
uv run pytest                                       # the Python suites
```

## Specifications

- `design_spec.md` — authoritative on the pharmacology.
- `docs/superpowers/specs/2026-12-17-serotonin-clpr-design.md` — authoritative on the software,
  including the ten decisions that override the pharmacology spec where it contradicts itself.
- `docs/superpowers/plans/2026-12-17-serotonin-clpr.md` — the implementation plan.
