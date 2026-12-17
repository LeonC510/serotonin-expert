# Design: CLP(R) maximum safe dosing of serotonergic drugs

Date: 2026-12-17
Status: approved pending review
Spec: `design_spec.md` (authoritative on pharmacology; this document is authoritative on software)

## Intent

Replace the café-recommender expert system with a program implementing `design_spec.md`:
given a patient's existing serotonergic regimen, compute the maximum safe dose of each
proposed drug, or prove no safe dose exists.

The *why*: CS152/SS152 joint final project. Two rubrics pull on the code. CS152 wants a
constraint-logic program whose completeness, efficiency and flaws can be analysed, with
readable Prolog source printed in an appendix. SS152 wants the neuroscience defensible.
Both are better served by a program that proves contraindications than by one that always
returns a number — an unsatisfiable CLP(R) store *is* the contraindication, which is the
project's central claim.

## Goals

- Every stage of the §1 chain lives in CLP(R): dose → plasma → occupancy → ρ → X → verdict,
  plus both ceilings, the Hunter gate, and the bisection search.
- Four distinct verdicts, never merged: feasible, no safe dose, gated, cannot assess.
- Two-screen GUI: existing prescriptions, then drugs to prescribe. No question threading.
- Code a marker can read. Succinct, general algorithms over case-by-case handling, comments
  only where the *why* isn't evident from the code.

## Non-goals

- Drug–drug pharmacokinetic interactions (spec limitation 11).
- Efficacy. Ceiling-only by design (limitation 7).
- Terminal interface. The GUI is the only front end.
- Natural-language output. Formatting is the GUI's job; Prolog returns terms.

## Anti-goals

Things that would make this a failure even if it ran:

- **Python computing anything.** If Python interpolates the table, picks a cell, bisects, or
  evaluates a constraint, the project stops being a CLP(R) project. Python's entire job is
  tkinter plus the pyswip bridge.
- **Merging "no safe dose" with "cannot assess."** Asserting a contraindication the evidence
  doesn't support, or silently ignoring a drug, are the two dangerous failures (§5.4).
- **Any protective effect raising a ceiling.** Antagonist and autoreceptor-agonist terms are
  clamped at no-effect (limitation 12).
- **Presenting an assumed occupancy as a sourced one** (limitation 4b-ii).

## Constraints

- SWI-Prolog `library(clpr)`, per the approved proposal. Not `clpBNR` (§4.3a).
- pyswip, tkinter, uv — all already in the repo.
- `rho.csv`: 5,760 rows, 3,360 cells, header `sert_occupancy, mao_inhibition,
  autoreceptor_blockade, releaser_efflux, rho, beyond_validity`. Verified on 2026-12-17:
  all-zero row is exactly ρ = 1.0; ρ is monotone non-decreasing across 23,036 of 23,040
  adjacent-cell steps. The four exceptions are the single slice §4.3 says to leave alone
  (sert 0, mao 0, efflux 0, ρ falling 1.000 → 0.995 across the blockade axis — integration
  noise at the baseline, far below interpolation error, nowhere near a ceiling). Do not clamp.
- **`csv_read_file/3` returns integers and floats as distinct terms**, so the stored `1`
  will not unify with `1.0` and exact-match cell lookup silently fails. Axis values and ρ are
  floated on load. Measured on 2026-12-17: load 47 ms, 50,000 indexed lookups 15 ms, axis
  levels 16/8/5/9, probe at (0.95, 0.9, 1.0, 0.0) returns 29.8304 against §4.3's 29.83.

## Approaches

**Chosen: ρ table as Prolog facts, quadrilinear interpolation as CLP(R) constraints,
bisection in Prolog.** Cell selection is clause lookup with first-argument indexing on the
SERT axis — exactly §4.3's "disjunction of linear constraints over grid cells, with clause
indexing selecting the cell". Within a cell the interpolation is linear in each axis, so it
posts cleanly into the store.

Rejected:

- *One pre-specialised clause per grid cell* (3,360 clauses with coefficients baked in). No
  faster than indexed fact lookup, and it bloats the source the CS152 appendix must print.
- *Table held in Python, rows handed to Prolog per query.* Breaks the "all calculations in
  CLP(R)" constraint and hands Python the interpolation.
- *`clpBNR` for genuine interval narrowing over the non-linear steps.* Would prove
  infeasibility without labelling, but the approved proposal specifies CLP(R) and §4.3a
  rules it out explicitly.

## Decisions taken in conversation

These ten override or resolve the spec where it is silent or self-contradictory. Each is
recorded here because the report will have to state them. Decisions 1–5 came from the design
conversation; 6–10 from a builder review of the first draft, which found four places where the
spec contradicts itself or outruns its evidence.

**The dosable set is five, not six** — citalopram, fluoxetine, sertraline, paroxetine and
venlafaxine XR. Both documents instruct the report to state this number; fenfluramine drops out
under decision 3, because the `releaser_efflux` axis runs 0–800 in units the spec never names
and Berger's release EC50 values are still unread, so `k_i = 2.228` reaches µg/L and stops
there. The point §5.5 wanted to make survives intact and gets sharper: the binding limit is
pharmacokinetic data, and class 5 cannot be dosed by anyone who has not read those figures.

### 1. θ saturates at 1, not at Meyer's asymptote

`θ_p = E_p/(1 + E_p)` with `E_p = Σ_i D_i/ED50_i`, reaching 1 as dose rises.

The spec assumes both answers in different places. §5.2's chronic sertraline figure of
60.5 mg/day can only be reproduced with Meyer's plasma asymptote of 92 %; §5.1 calibrates
`X_max` on "4.26× at 95 % occupancy", which that asymptote makes unreachable (it caps a
reuptake blocker at ρ = 3.26). Three readings of the same spec give three answers to the same
question:

| Reading | chronic sertraline | max ρ, blocker alone |
|---|---|---|
| `θ = E/(1+E)` — **chosen** | 36.4 mg/day | unbounded |
| `θ = 0.92·E/(1+E)`, plasma route | 60.6 mg/day | 3.26 |
| `θ = 0.90·D/(ED50+D)`, Meyer's dose form | 72.8 mg/day | 3.26 |

Chosen because it is what §4.2 literally writes, it makes the dose and plasma routes
algebraically identical as §4.2 claims they are, it keeps the whole 0–0.99 grid reachable so
§5.1's anchor stands, and it treats the 90/92 asymptotes as the PET measurement artefacts
they are. **Consequence: §5.2's dose table is superseded.** The report cites recomputed
figures, and must say why — §4.1's claim that the two routes agree to 2 % holds only away
from the asymptote; near 80 % occupancy they diverge by 20 %.

### 2. `X = ρ`, and the equivalence is a reportable finding

§4.4 option 2. `X_max = 4.8` exactly as §5.1 derives it.

This was reached the long way. Option 3 was chosen first and `X_max` recalibrated to
`X(4.8) = 3.187` to stop the saturable term loosening the ceiling 2.4×. But X is a strictly
monotone hyperbola in ρ, so `X ≤ X(4.8)` is **identically** `ρ ≤ 4.8` — for every Kd and e0.
Verified across Kd ∈ {1, 2, 5, 10, 50} nM: the ceiling is bit-identical at every point.

So under self-consistent calibration, §4.4's recommended option cannot change a single
verdict, and the Kd sweep it was supposed to feed shows nothing. Pinning `X_max` at 3.187
while Kd moves would give the sweep content, but at Kd = 1 nM the attainable maximum of X is
`(Kd + e0)/e0 = 2.302`, below the threshold, so the toxicity constraint would silently cease
to exist.

The report states this as a result: receptor saturation is real (limitation 10 stands) but
it is **unobservable in this model's verdicts**, because every threshold the model has is
calibrated in the same units it would transform. That is a stronger claim than §4.4's
recommendation and it was not obvious in advance. The Kd sweep is dropped; the φ and `X_max`
bracket sweeps remain.

### 3. `present_only` handled per class, following §5.5's own table

Limitation 4b-ii leaves this to the implementer. The per-class rule:

| Class | Drugs | Handling |
|---|---|---|
| 6, MAO | phenelzine, tranylcypromine, isocarboxazid | near-complete inhibition from mechanism; costs 1.29×, declared |
| 6, MAO | moclobemide 0.74, St John's wort < 0.05 | sourced occupancy (Sacher et al. 2011) |
| 7, receptor | cyproheptadine, sumatriptan | **assume absent** — the antagonist term is clamped to (0, 1], so omitting it is conservative by construction and free |
| 8, autoreceptor | pindolol | **bracket** blockade 0 → 1 |
| 8, autoreceptor | buspirone | **no effect.** It is a 5-HT1A *agonist*, and §4.3 clamps agonism at no credit, i.e. blockade 0 |
| 5, releaser | MDMA, fenfluramine | **bracket** over the efflux axis |
| 4, reuptake | tramadol | no entry in §5.5's table and no `k_i`; falls through to `unknown` |

Bracketing is two runs of the bisection already specified, since ρ is monotone in all four
axes. No interval library needed. The threshold for "span too wide ⇒ verdict 4" is **1.75×**
on the resulting dose ceiling, which is the `X_max` calibration span §5.5 offers as the
yardstick for uncertainty the model already concedes.

**Measured consequence: every bracket resolves to verdict 4.** Against a chronic sertraline
ceiling, pindolol spans 36.4 → 13.1 mg/day, a factor of 2.78; MDMA and fenfluramine span
36.4 mg/day → infeasible at zero sertraline dose, because efflux 800 alone gives ρ = 5.44.
Both exceed 1.75×. So the bracketing machinery is implemented and correct, and in practice
classes 5 and 8 always return "cannot assess". The report must say so rather than present
bracketing as something that yields intervals — and it undercuts §5.5's claim that MDMA +
sertraline is answerable. That claim depended on knowing where MDMA sits on the efflux axis,
which nobody does until Berger's figures are read.

Known costs: tramadol becoming `unknown` makes spec test case 5 return verdict 4. Buspirone
is now inert at both of its classes — it has no 5-HT2A affinity either — which
under-represents the 33 serotonin-syndrome case reports §2 cites, and goes in Limitations.
Test cases 4 and 6 survive as negative controls, but case 6 now passes trivially, since
assuming class 7 absent makes the clamped antagonist term identically 1.

### 4. Course is an output, so the answer is a frontier

The adaptation constraint `(ρ−1)·(1 − e^(−T/τ)) ≤ 1.361` makes dose and course trade off:
there is no single maximum of both. Each proposed drug therefore returns max dose at 7, 14,
28, 90 days and chronic — one bisection per course length, five short queries. Reads directly
as "263 mg for a week, or 36 mg indefinitely", and avoids picking a point on that curve
arbitrarily.

### 5. Per-drug ceilings, computed independently

With several drugs proposed, each gets its ceiling with the other *proposed* drugs at zero,
and the output says so. A joint maximum is not unique — §4.3a's "label one axis at a time"
silently favours whichever drug is labelled first, and presenting one arbitrary vertex of the
feasible region as *the* answer would misrepresent it. Existing regimen drugs are always held
at their entered doses.

### 6. Verdict 2 means infeasible as the dose approaches zero

No minimum-dose floor. The store is unsatisfiable for every positive dose only when the
**existing regimen alone** already breaks a ceiling.

The alternative was a per-drug minimum labelled dose, so that a ceiling below the label
minimum reads "no safe dose". That was rejected: it would import an efficacy notion the model
explicitly disclaims (limitation 7), and the floor would be doing the work the constraint
chain is supposed to do.

**This changes the project's headline claim and the report must lead with it.** §5.4 calls
verdict 2 "the headline capability" and §7 case 2 expects phenelzine + SSRI to be infeasible.
It is not: phenelzine alone reaches only ρ = 1.302 against a chronic ceiling of 2.361, so the
honest answer is a small positive dose — about 20 mg/day sertraline, which is exactly what
§5.2's own table reports. The two sections of the spec contradict each other and §5.2 is
right.

So: **test case 2 is amended** from "infeasible" to "a ceiling far below the labelled range",
and the report says that an unsatisfiable store is a capability the architecture genuinely
has while being one this parameterisation rarely exercises. That is a more interesting
finding than the original claim, and pretending otherwise would be the automation bias §9
warns about, aimed at ourselves.

### 7. `beyond_validity` fails a trial; verdict 4 only on the answer

A flagged trial dose is treated as failing the ceiling, so bisection walks away from it like
any other infeasible point. Verdict 4 fires only if the **returned answer**, or the regimen at
zero proposed dose, sits in flagged territory. A cell counts as flagged if any of its 16
corners is.

The flag starts at MAO ≥ 0.7, so every irreversible-MAOI regimen crosses flagged cells during
the search. Treating any flagged cell *anywhere in the search* as verdict 4 — the most literal
reading of §4.3 — would convert most MAOI regimens from a dose into "cannot assess", which
lands on this document's own anti-goal from the opposite side. Checking only at zero dose
would let the program return a confident number whose feasibility boundary sits in
extrapolated territory.

### 8. `m_cyp` comes from CPIC where CPIC gives a number, and 1.0 everywhere else

Retrieved from Bousman et al. 2023 (Tables 2a, 2c, 3a, 3b, 4) on 2026-12-17. §4.1's
instruction to invert CPIC's percentage dose adjustment "for each drug and phenotype" cannot
be followed as written, because the 2023 guideline mostly replaced percentages with
qualitative advice:

| Drug | Enzyme | `m_cyp` where numeric |
|---|---|---|
| citalopram | CYP2C19 | PM / likely PM: 50 % of maintenance ⇒ **2.0** (Strong) |
| sertraline | CYP2C19 | PM / likely PM: 50 % ⇒ **2.0** (Moderate) |
| sertraline | CYP2B6 | PM: 25 % reduction ⇒ **1.333** (Optional); combined cells per Table 5 |
| paroxetine | CYP2D6 | PM: 50 % starting and maintenance ⇒ **2.0** (Moderate) |
| fluoxetine | — | **none at any phenotype.** CPIC level C, no gene-based recommendation |
| venlafaxine | CYP2D6 | **no numeric at any phenotype.** PM advice is "use an alternative"; CPIC declines a reduction because it may compromise efficacy |

Everything else is `m_cyp = 1.0`, including every intermediate and ultrarapid cell, where the
advice is "slower titration" or "consider an alternative" rather than a factor. Inventing
multipliers for those is precisely the false precision §4.1 forbids.

Three consequences. The patient panel needs **three** dropdowns, not two — sertraline is also
governed by CYP2B6. **Test case 7 is amended** to use citalopram, sertraline or paroxetine,
since a poor-metaboliser phenotype moves nothing for fluoxetine or venlafaxine. And
citalopram's FDA cap of 20 mg/day in CYP2C19 poor metabolisers is a QT-interval constraint,
not a serotonergic one, so it is reported as an annotation on the frontier rather than posted
into the store — the model would otherwise appear to derive it.

### 9. Doses beyond the label maximum are flagged, not capped

`drugs.pl` carries a label maximum per dosable drug, and frontier entries above it are marked
"beyond label". Limitation 4c says `k_i` is a therapeutic-range average that must not be
extrapolated to overdose, and the frontier reaches 223.5 mg/day sertraline at 7 days against a
200 mg label maximum. (Measured. An earlier draft said 262.7, read off the 7-day adaptation
ceiling alone; §5.1's toxicity ceiling binds first at short courses, which is §5.2's own point.)

Flagged rather than capped because the extrapolation is about the *validity of `k_i`*, not
about the dose being forbidden: capping would silently present a clipped number as the
constraint's answer and hide that the model is loose there. This is the same stance §4.3 takes
on `beyond_validity`.

### 10. Test case 3 is dropped

"Fluoxetine on board, MAOI proposed — infeasible now, feasible after a washout" cannot run.
There is no elimination or half-life term anywhere in §4.1–4.5, no "stopped N days ago" input,
and every MAOI is `present_only` so none can be proposed. Recorded as future work: a washout
needs a per-drug half-life and a time-since-stopping input, which is a model extension rather
than an implementation detail.

## The program

### Prolog

| File | Holds |
|---|---|
| `drugs.pl` | fact base: drug, class membership with potency, status (`dosable`/`present_only`/`unknown`), sourced-occupancy anchors, CPIC `m_cyp` multipliers |
| `rho.pl` | loads `rho.csv` into `rho_grid/6`, axis level lists, cell selection, quadrilinear interpolation in log ρ posted as CLP(R) constraints |
| `chain.pl` | §4.1 → §4.5: dose → plasma → occupancy → ρ → X → A, as one constraint-posting predicate |
| `hunter.pl` | §5.3 Hunter criteria, pure Prolog, no arithmetic |
| `solve.pl` | verdicts, bisection, bracketing; the single entry point Python queries |

The table is read from `rho.csv` at load with `library(csv)`, not transcribed into Prolog
facts. An earlier draft of this document generated a 5,760-fact source file; that was wrong.
Reading the CSV keeps one source of truth, avoids 5,760 lines of generated code in the
appendix, and makes the φ ∈ {0, 0.5, 1} sensitivity sweep a matter of pointing at a different
file rather than re-running a generator. Load costs 47 ms, and `compile_predicates/1` after
assertion restores static first-argument indexing, so lookup is unaffected.

The baseline row is checked on load, numerically rather than by unification, and a mismatch
throws. A silently inverted axis returns a confident wrong dose instead of crashing, which
§4.3 calls the most dangerous class of error here — and since the table is now read at runtime
and can be swapped, the check matters more, not less.

### Python

| File | Holds |
|---|---|
| `expert.py` | pyswip bridge: consult, query, marshal terms. Adapted from the existing one, minus the `ask_user` foreign predicate |
| `gui.py` | the two screens and the results view |
| `gui_style.py` | colours, fonts, layout. Adapted from the existing one |
| `main.py` | entry point |

No background thread: the run is one bounded query with no interactive callbacks, so it
cannot block on user input. If the full solve proves slow enough to freeze the window, the
fix is to report progress per drug, not to reintroduce threading.

### Screens

Step 1 — existing prescriptions. One row per drug in the fact base, dose and course both
blank by default. Blank means not taken. A patient panel alongside: metaboliser phenotype,
and Hunter sign checkboxes for the §5.3 gate.

```
  EXISTING REGIMEN                              PATIENT
  drug             dose mg/day   course days    CYP2D6   [normal v]
  citalopram       [        ]    [        ]     CYP2C19  [normal v]
  fluoxetine       [     20 ]    [     60 ]     CYP2B6   [normal v]
  sertraline       [        ]    [        ]
  ...                                           signs now
  phenelzine       [x] present                  [ ] spontaneous clonus
  moclobemide      [ ] present   (74%, sourced) [ ] ocular clonus
  cyproheptadine   [ ] present   (no effect     [ ] inducible clonus
                                  modelled)     [ ] agitation
  pindolol         [ ] present   (bracketed)    [ ] diaphoresis
  tramadol         [ ] present   (unknown ->    [ ] tremor
                                  cannot assess) [ ] hyperreflexia
                                                [ ] hypertonia
                                                [ ] temp above 38 C
                                      [ next > ]
```

`present_only` drugs show a presence checkbox instead of a dose field, because the program
must not accept a dose it cannot convert (§5.5), and each is labelled with what its presence
will actually do — sourced occupancy, assumed, bracketed, or no effect modelled. Labelling is
not decoration: ticking cyproheptadine changes nothing, and a user who cannot see that would
reasonably assume it did. `unknown` drugs are listed too, since ticking one is how a user
tells the program there is something it cannot represent, which forces verdict 4 rather than a
silently permissive answer.

Step 2 — drugs to prescribe. Checklist of the five dosable drugs; nothing else can take a dose
variable.

```
  PRESCRIBE                     [ ] paroxetine
  [ ] citalopram                [ ] venlafaxine XR
  [ ] fluoxetine
  [x] sertraline
                      [ < back ]          [ calculate ]
```

Results — one block per proposed drug, with the frontier and the verdict.

```
  sertraline                                   feasible
    7 d    223.5 mg/day *    28 d      58.2 mg/day
    14 d   116.1 mg/day      90 d      36.7 mg/day
                             chronic   36.4 mg/day
    binding constraint: adaptation (rho <= 2.36)
    * beyond the 200 mg/day label maximum; k_i is not valid there

  citalopram                                   feasible
    chronic  19.8 mg/day
    phenelzine on board, MAO inhibition assumed near-complete
    from mechanism, not measured
    far below the 20-40 mg/day labelled range

  pindolol in regimen                          cannot assess
    autoreceptor blockade unmeasured; bracketing 0 to 1 moves the
    ceiling 2.78x, above the 1.75x the model already concedes
```

## Testing

The spec's test cases plus the efficiency measurement, as Prolog tests runnable with `swipl`,
since the logic they exercise is all Prolog. Four expectations change, each traced to a
decision above, and the report must list them rather than quietly ship a passing suite:

| Case | Spec expects | Now expects | Why |
|---|---|---|---|
| 2 | infeasible | ceiling ≈ 20 mg/day, far below label | decision 6 — ρ = 1.302 from phenelzine alone |
| 3 | infeasible, then feasible after washout | dropped | decision 10 — no elimination term exists |
| 5 | feasible, both reduced | verdict 4 | decision 3 — tramadol has no `k_i`, falls to `unknown` |
| 7 | lower ceiling | lower ceiling, but only for citalopram, sertraline or paroxetine | decision 8 — CPIC gives fluoxetine and venlafaxine no number |

Case 6 still passes but no longer tests anything, since class 7 is assumed absent (decision 3).

Separately, and worth more than the case list: assert the table baseline row numerically, and
assert that ρ is monotone non-decreasing in each axis except the one documented slice. Those
two catch the inverted-axis failure the spec warns about, which returns a confident wrong dose
rather than crashing.

## Left to the builder

- Exact widget arrangement within each screen; the sketches above fix content, not pixels.
- Bisection tolerance and iteration cap. §4.3a suggests ~20 iterations; pick what gives
  three significant figures on dose and state it.
- Whether the five course lengths are five separate bisections or one bisection with the
  course as a second labelled axis. Five is simpler and the cost is trivial.
- How the sensitivity sweeps (φ and the `X_max` bracket; Kd is dropped per decision 2) are
  driven — a flag, a separate
  predicate, or a test. They must be runnable, since three of the report's claims depend on
  them, but they need not be in the GUI.
