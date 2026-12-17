# Maximum safe dosing of serotonergic drugs, in CLP(R)

Given a patient's existing serotonergic regimen, this program computes the maximum safe
dose of each proposed drug — as a frontier over course lengths — or proves that no safe
dose exists.

The claim it makes is about the *proof*, not the number. `library(clpr)` holds the
non-linear stages of the chain passive until something grounds them; with every dose
given, the whole store activates and the solver decides feasibility outright. **An
unsatisfiable store is the contraindication.** Bisection is what supplies groundness when
a dose is the unknown: each trial value activates the chain, and the solver does the
substantive work while the search only decides where to look.

Every calculation is in Prolog. Python draws the window and nothing else.

## Running it

```
uv run python main.py                              # the GUI
uv run pytest                                      # the Python suites
swipl -g run_tests -t halt test_drugs.pl           # fact base
swipl -g run_tests -t halt test_rho.pl             # table and interpolation (~18 s)
swipl -g run_tests -t halt test_chain.pl           # the chain and both ceilings
swipl -g run_tests -t halt test_hunter.pl          # the clinical gate
swipl -g run_tests -t halt test_solve.pl           # verdicts and bisection
swipl -g run_tests -t halt test_cases.pl           # the specification's §7 cases
swipl -g run_tests -t halt test_sweeps.pl          # sensitivity analyses
swipl -q -g 'sweeps:report' -t halt sweeps.pl      # print the sweeps and timings
```

## The files

| Prolog | Holds |
|---|---|
| `drugs.pl` | fact base: status, class membership, Meyer's PK constants, occupancy anchors, CPIC `m_cyp`, label maxima |
| `rho.pl` | loads `rho.csv` into indexed facts, axis levels, cell selection, quadrilinear interpolation in log ρ |
| `chain.pl` | §4.1 → §4.5: dose → plasma → occupancy → ρ → X → A, and both ceilings |
| `hunter.pl` | §5.3 Hunter criteria. Pure logic, no arithmetic |
| `solve.pl` | verdicts, bisection, bracketing, and the JSON boundary Python queries |
| `sweeps.pl` | the φ and `X_max` sensitivity analyses and the efficiency measurement |
| `main.pl` | loads the five modules |

| Python | Holds |
|---|---|
| `expert.py` | the pyswip bridge. No foreign predicates, no background thread |
| `gui.py` | the two input screens and the results view |
| `gui_style.py` | palette, fonts, window shell |
| `main.py` | entry point |

`images/` is left over from the café recommender this replaced and is unused.

## Decisions that override `design_spec.md`

The software design doc states these ten in full, with the reasoning. In short:

1. **θ saturates at 1**, not at Meyer's fitted 90 %/92 % asymptotes, which are PET
   measurement artefacts. §5.2's dose table is superseded.
2. **`X = ρ`, `X_max = 4.8`.** §4.4's recommended saturable term is *provably* unable to
   change a verdict, because `X ≤ X(4.8)` is identically `ρ ≤ 4.8` for every Kd. The Kd
   sweep is dropped; that equivalence is reported as a finding.
3. **`present_only` is handled per class.** Class 7 assumed absent, class 6 from
   mechanism or a sourced anchor, buspirone inert (it is an agonist), pindolol and both
   releasers bracketed. Every bracket exceeds the 1.75× the model already concedes
   (linezolid and methylene blue 2.29×, pindolol 2.78×, both releasers unbounded), so
   classes 5 and 8 always return "cannot assess" — *derived*, not asserted.
4. **Course is an output**, so the answer is a frontier at 7, 14, 28, 90 days and chronic.
5. **Per-drug ceilings**, each computed with the other proposed drugs at zero.
6. **Verdict 2 means infeasible as the dose approaches zero** — no minimum-dose floor.
7. **A flagged cell fails a trial**; verdict 4 fires on the regimen at zero dose.
8. **`m_cyp` from CPIC only where CPIC gives a number**, 1.0 elsewhere; three enzymes.
9. **Doses beyond the label maximum are flagged, not capped.**
10. **Test case 3 is dropped** — there is no elimination term to wash out.

## Corrections made during implementation

Five places where following the specification literally, or where a silence in it, would
have produced a wrong or misleading answer. All five are in the source at the point they
apply.

- **The Hunter criteria were wrong in §5.3** and would have failed to gate two
  presentations that meet them: ocular clonus with diaphoresis, and inducible clonus with
  agitation. §5.3 pairs each clonus with one autonomic sign; the published rules pair
  *either* clonus with *either* sign. This was a fail-open in the one part of the program
  whose job is to refuse to compute a dose. Verified against Ables & Nagubilli,
  *Am Fam Physician* 2010;81(9):1139-42 (PMID 20433130), which reproduces the rules
  verbatim; the seven-feature set is confirmed in Dunkley et al. 2003
  (doi:10.1093/qjmed/hcg109).
- **§4.1's `C = k·D/m_cyp` is inverted.** With the tabulated `m_cyp = 2.0` for a poor
  metaboliser, dividing halves the concentration and so *doubles* the permitted dose,
  against CPIC's "50 % of maintenance" and against §7 case 7's own expectation. The
  implementation multiplies, which is right at both ends.
- **The 7-day sertraline figure is 223.5 mg/day, not 262.7.** 262.7 came from the 7-day
  adaptation ceiling alone; §5.1's toxicity ceiling binds first at short courses, which
  is §5.2's own point. 223.5 agrees with §5.2's drug-naive toxicity figure of 223.7.
- **`library(clpr)` has no `exp` or `log` at all** — not merely "holds them passive". It
  does hold *products* passive and activates them on groundness, as §4.3a claims, and it
  accepts `min`/`max`/`abs`. So the interpolation posts a linear constraint over ground
  log-corner values and exponentiates back in Prolog arithmetic. The completeness
  analysis should say this.
- **A drug both entered and proposed had no rule, and the honest reading is the total.**
  Neither document contemplates prescribing a drug the patient is already taking. Pooling
  the entered dose with the trial dose answers "how much *more*", which is arithmetically
  sound but is presented in the results view as that drug's maximum dose; a prescriber
  reading 6.3 mg/day for a patient on 30 mg is being told the wrong thing. The entered
  dose is dropped before the search, so the figure is the maximum *total* daily dose, and
  a note says the entered dose was replaced. A bracket whose tight end admits no dose at
  all is likewise reported as unbounded rather than as a number.

## What the program reproduces, and what it finds

Measured against the specification's own recomputed figures:

| Quantity | Specification | Measured |
|---|---|---|
| chronic sertraline, drug-naive | 36.4 mg/day | 36.3 |
| chronic sertraline + MAOI 0.99 | 15.9 | 15.9 |
| chronic sertraline, autoreceptor blocked | 13.1 | 13.1 |
| 28-day sertraline | 58.3 | 58.2 |
| `X_max` bracket span, drug-naive | 1.75× (302.8 → 172.5) | 1.75× (302.5 → 172.4) |
| pindolol bracket span | 2.78× | 2.78× |

Three findings the specification does not contain:

- **Solve time is flat in regimen size** — 374 ms at zero drugs, 353 ms at seven, and
  slightly *decreasing*, because a fuller regimen means a lower ceiling and the doubling
  phase of the upper-bound search terminates sooner. Cost is dominated by the bisection
  count (five courses × up to 40 iterations × a 16-corner interpolation), not by the
  number of drugs.
- **Two irreversible MAOIs leave the grid.** Their occupancies pool to θ = 0.995, past
  the MAO axis's top level of 0.99, so the program returns "no safe dose" rather than
  extrapolating. Even phenelzine with St John's wort reaches 0.99001.
- **The chronic ceiling sits below the labelled minimum** for sertraline: 36.3 mg/day
  against a 50–200 mg range. This is §4.5's ceiling-only caveat made concrete — the model
  can return a maximum safe dose beneath the minimum effective dose and cannot know it.
  Asserted as test case 1b so the report cannot overlook it.

## Known gaps

- **`sweeps:phi_sweep/2` needs ρ tables this repository does not carry.** φ ∈ {0, 0.5, 1}
  means one table per value, and only φ = 1 (`rho.csv`) exists; generating the others
  means re-running the §3 ODE model, which lives outside this program. The predicate is
  parameterised by file and runs as soon as those tables exist.
- **Classes 1 and 3 have no entry in the GUI.** Class 3 cannot move a ceiling once capped
  at 1, and class 1 needs a µM serum tryptophan input plus a refusal path above 250 µM.
- **Adaptation runs on one clock, shared by the whole regimen.** §5.2's factor
  `φ(t) = 1 − e^(−t/17.5 d)` is applied to the combined ρ at the course being asked
  about, so there is no per-drug time-so-far. The 7-day row therefore treats every drug
  in the combination as 7 days old, including ones the patient has been taking for
  years and whose adaptation headroom is already spent — the permissive direction. A
  per-drug clock would need ρ decomposed by drug, which the 4-axis grid cannot give:
  ρ is computed from *pooled* occupancies, not from a sum of per-drug contributions.
  The GUI accordingly asks for no course length on the existing regimen; collecting one
  implied the answer used it.
- **Decision 7's answer-side validity check cannot fire.** A flagged trial is rejected
  during the search, so the returned dose is unflagged by construction; only the
  zero-dose check can produce verdict 4 on validity grounds.

## Specifications

- `design_spec.md` — authoritative on the pharmacology.
- `docs/superpowers/specs/2026-12-17-serotonin-clpr-design.md` — authoritative on the
  software, and the source of the ten decisions above.
- `docs/superpowers/plans/2026-12-17-serotonin-clpr.md` — the implementation plan.
