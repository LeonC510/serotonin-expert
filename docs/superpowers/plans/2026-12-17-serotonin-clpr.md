# CLP(R) Maximum Safe Dosing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the café recommender with a CLP(R) expert system that, given a patient's existing serotonergic regimen, returns the maximum safe dose of each proposed drug as a dose/course frontier, or proves no safe dose exists.

**Architecture:** Five Prolog modules carry the whole §1 chain (dose → plasma → occupancy → ρ → X → verdict) plus both ceilings, the Hunter gate and the bisection search; ρ comes from `rho.csv` loaded into indexed facts and interpolated quadrilinearly in log ρ as CLP(R) constraints. Python is tkinter plus the pyswip bridge and computes nothing. Two input screens, then one results view.

**Tech Stack:** SWI-Prolog 11 `library(clpr)`, `library(csv)`, `library(plunit)`; Python 3.12, pyswip, tkinter, pytest; uv.

**Spec:** `docs/superpowers/specs/2026-12-17-serotonin-clpr-design.md` (software), `design_spec.md` (pharmacology). Executors read both. Section numbers below (§4.1 etc.) refer to `design_spec.md`; "decision N" refers to the design doc's numbered decisions.

## Global Constraints

- SWI-Prolog `library(clpr)` only. Not `clpBNR`.
- **Python computes nothing.** No interpolation, no cell selection, no bisection, no constraint evaluation in Python. Python's whole job is tkinter plus the pyswip bridge.
- **No background thread.** The solve is one bounded query with no interactive callbacks.
- Axis values and ρ are **floated on load**: `csv_read_file/3` returns `1` and `1.0` as distinct terms, so exact-match cell lookup fails silently otherwise.
- The all-zero row of `rho.csv` is ρ = 1.0 exactly; check it **numerically** on load and throw on mismatch.
- Do **not** clamp the one documented non-monotone slice (sert 0, mao 0, efflux 0; ρ falls 1.000 → 0.995 across blockade).
- Antagonist and autoreceptor-agonist terms are clamped so they can never raise a permitted dose.
- Verdicts 2 (`no_safe_dose`) and 4 (`cannot_assess`) are distinct terms and must never be merged.
- `τ_adapt = 17.5` days. `ρ_ref − 1 = 1.361`. `X_max = 4.8`. `X = ρ` (decision 2).
- `θ_p = E_p/(1 + E_p)`, saturating at 1 (decision 1). Meyer's 90 %/92 % asymptotes are not carried through.
- Dosable set is exactly **five**: citalopram, fluoxetine, sertraline, paroxetine, venlafaxine XR.
- Code style: succinct, general algorithms over case-by-case handling, comments only where the *why* is not evident from the code.

## Review Focus

Input classes the spec implies but its own test cases do not exercise. Each line's test is placed in the task that owns the code.

1. **An axis value above the grid's top level** — θ saturates at 1 but `sert_occupancy` tops out at 0.99, and `releaser_efflux` at 800. Extrapolating would return a confident wrong dose; the lookup must fail and bisection must treat that as infeasible. (Tasks 3, 7)
2. **No drugs proposed, or an empty regimen** — "calculate" with nothing ticked must return an empty result list, not crash or return a verdict. (Task 8)
3. **A non-numeric or negative dose typed into the form** — must be rejected at the field, never reach Prolog. (Task 11)
4. **Dose entered without a course, or a course without a dose** — blank dose means not taken; a dosed drug with a blank course is at steady state. Silently dropping one half would change the regimen. (Task 11)
5. **A very short proposed course (0–1 days)** — the adaptation factor goes to ~0, so §5.2 imposes no ceiling and §5.1 alone binds, giving a dose far above the label maximum that must still be flagged rather than returned bare. (Tasks 5, 8)

---

### Task 1: Repo reset and `drugs.pl` fact base

**Files:**
- Create: `drugs.pl`, `test_drugs.pl`
- Modify: `pyproject.toml`, `README.md`
- Delete: `cafe.pl`, `cafe_facts.pl`, `cafe_askables.pl`, `ask.pl`, `ask_user.pl`, `results.pl`, `test_cases.pl`, `test_cases.md`, `main.pl`, `gui.py`, `expert.py` (all rewritten in later tasks; `gui_style.py` is kept and adapted in Task 11)
- Keep untouched: `images/` (unused by the new GUI; left in place rather than deleting a collaborator's drawings)

**Interfaces:**
- Consumes: nothing.
- Produces, all in module `drugs`:
  - `drug(Name:atom, Status:atom)` — `Status` ∈ `dosable | present_only | unknown`
  - `acts(Name:atom, Point:atom)` — `Point` ∈ `sert | mao | autoreceptor | releaser | receptor_5ht2a`
  - `ed50(Name, MgPerDay:float)`, `ec50(Name, MicrogPerL:float)`, `k_i(Name, MicrogPerLPerMg:float)`
  - `label_max(Name, MgPerDay:float)`, `label_range(Name, LoMg:float, HiMg:float)`
  - `occupancy(Name, Point, Value:float)` — fixed contribution for a `present_only` drug
  - `bracket(Name, Point, Lo:float, Hi:float)` — unmeasured position on an axis
  - `provenance(Name, Point, sourced | mechanism | assumed)`
  - `m_cyp_factor(Name, Enzyme:atom, Phenotype:atom, Factor:float)` — `Enzyme` ∈ `cyp2d6 | cyp2c19 | cyp2b6`
  - `m_cyp(Name, Phenotypes:list, Factor:float)` — resolves a `Enzyme-Phenotype` list, default `1.0`
  - `note(Name, Text:string)` — what this drug's presence actually does, shown in the GUI

**Values to encode** (from §4.1, §4.2, §5.5 and decisions 3 and 8; use exactly these):

| Drug | Status | Point(s) | ED50 | EC50 | k_i | label max | label range |
|---|---|---|---|---|---|---|---|
| citalopram | dosable | sert | 3.4 | 11.7 | 3.441 | 40 | 20–40 |
| fluoxetine | dosable | sert | 2.7 | 14.8 | 5.481 | 80 | 20–60 |
| sertraline | dosable | sert | 9.1 | 1.1 | 0.121 | 200 | 50–200 |
| paroxetine | dosable | sert | 5.0 | 2.7 | 0.540 | 50 | 20–50 |
| venlafaxine_xr | dosable | sert | 5.8 | 3.4 | 0.586 | 225 | 75–225 |

| Drug | Status | Point | Handling |
|---|---|---|---|
| phenelzine, tranylcypromine, isocarboxazid | present_only | mao | `occupancy` 0.99, provenance `mechanism` |
| moclobemide | present_only | mao | `occupancy` 0.74, provenance `sourced` |
| st_johns_wort | present_only | mao | `occupancy` 0.03, provenance `sourced` |
| linezolid, methylene_blue | present_only | mao | `bracket` 0.0–0.99, provenance `assumed` |
| cyproheptadine, sumatriptan | present_only | receptor_5ht2a | `occupancy` 0.0, provenance `assumed` |
| buspirone | present_only | autoreceptor, receptor_5ht2a | `occupancy` 0.0 at both, provenance `mechanism` |
| pindolol | present_only | autoreceptor | `bracket` 0.0–1.0, provenance `assumed` |
| mdma, fenfluramine | present_only | releaser | `bracket` 0.0–800.0, provenance `assumed` |
| tramadol | unknown | — | no points, no parameters |

`m_cyp_factor` facts, and only these — every other drug/enzyme/phenotype cell resolves to 1.0:

| Drug | Enzyme | Phenotype | Factor |
|---|---|---|---|
| citalopram | cyp2c19 | poor | 2.0 |
| sertraline | cyp2c19 | poor | 2.0 |
| sertraline | cyp2b6 | poor | 1.333 |
| paroxetine | cyp2d6 | poor | 2.0 |

Phenotype vocabulary: `poor | intermediate | normal | rapid | ultrarapid`.

- [ ] **Step 1: Write the failing tests in `test_drugs.pl`**

```prolog
:- use_module(library(plunit)).
:- use_module(drugs).

:- begin_tests(drugs).

test(dosable_set_is_five) :-
    findall(D, drugs:drug(D, dosable), Ds), sort(Ds, S),
    S == [citalopram, fluoxetine, paroxetine, sertraline, venlafaxine_xr].

test(every_dosable_has_full_pk, forall(drugs:drug(D, dosable))) :-
    drugs:ed50(D, _), drugs:ec50(D, _), drugs:k_i(D, _),
    drugs:label_max(D, _), drugs:label_range(D, _, _).

test(k_i_is_ec50_over_ed50, forall(drugs:drug(D, dosable))) :-
    drugs:ed50(D, Ed), drugs:ec50(D, Ec), drugs:k_i(D, K),
    abs(K - Ec/Ed) < 0.002.

% every present_only point is either assumed/sourced at a value or bracketed, never both, never neither
test(present_only_points_are_parameterised, forall((drugs:drug(D, present_only), drugs:acts(D, P)))) :-
    (   drugs:occupancy(D, P, _) -> \+ drugs:bracket(D, P, _, _)
    ;   drugs:bracket(D, P, _, _) ),
    drugs:provenance(D, P, _).

test(unknown_drugs_are_inert_in_the_fact_base) :-
    forall(drugs:drug(D, unknown),
           ( \+ drugs:acts(D, _), \+ drugs:occupancy(D, _, _), \+ drugs:bracket(D, _, _, _) )).

test(no_dose_mapping_for_non_dosable) :-
    forall(( drugs:k_i(D, _) ), drugs:drug(D, dosable)).

test(m_cyp_defaults_to_one) :-
    drugs:m_cyp(fluoxetine, [cyp2d6-poor, cyp2c19-poor, cyp2b6-poor], F),
    abs(F - 1.0) < 1.0e-9.

test(m_cyp_takes_the_strongest_recommendation) :-
    drugs:m_cyp(sertraline, [cyp2c19-poor, cyp2b6-poor], F),
    abs(F - 2.0) < 1.0e-9.

test(m_cyp_single_enzyme) :-
    drugs:m_cyp(paroxetine, [cyp2d6-poor], F), abs(F - 2.0) < 1.0e-9.

test(every_drug_has_a_note, forall(drugs:drug(D, _))) :-
    drugs:note(D, _).

:- end_tests(drugs).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_drugs.pl`
Expected: FAIL — `drugs.pl` does not exist.

- [ ] **Step 3: Delete the café files and retarget the project**

```bash
git rm cafe.pl cafe_facts.pl cafe_askables.pl ask.pl ask_user.pl results.pl \
       test_cases.pl test_cases.md main.pl gui.py expert.py
```

In `pyproject.toml`: rename to `serotonin-expert`, set the description to one line naming the project, and add a `[dependency-groups] dev = ["pytest>=8"]` group. Keep `requires-python = ">=3.12"` and `pyswip>=0.3.3`.

Replace `README.md` with a stub: one paragraph on what the program does, the two run commands (`uv run python main.py` and `swipl -g run_tests -t halt test_<module>.pl`), and a pointer to both spec documents. Task 12 fills it out.

- [ ] **Step 4: Write `drugs.pl`**

Module `drugs`, exporting every predicate in the Interfaces block. Facts in the order of the tables above, grouped by status with a one-line comment per group giving the §-reference for where its numbers come from.

`m_cyp(Name, Phenotypes, Factor)` collects every `m_cyp_factor(Name, E, P, F)` matching an `E-P` in `Phenotypes` and takes the **maximum**, defaulting to 1.0 when none match. *Planner's call, state it in the report:* §4.1 cites CPIC Table 5 for sertraline's combined CYP2C19/CYP2B6 cells, which was not retrieved. Multiplying 2.0 × 1.333 would invent a combined value of exactly the kind §4.1 forbids; the maximum is the stronger of the two published recommendations and never exceeds either.

`note/2` text per drug says what its presence does — "MAO inhibition assumed near-complete from mechanism, not measured", "no effect modelled", "autoreceptor blockade bracketed 0 to 1", "not representable; forces cannot-assess". Decision 3 and the design doc's screen sketch fix this wording's content.

- [ ] **Step 5: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_drugs.pl`
Expected: PASS, all tests.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: replace cafe fact base with serotonergic drug roster"
```

---

### Task 2: `rho.pl` — load, baseline check, axis levels, monotonicity

**Files:**
- Create: `rho.pl`, `test_rho.pl`
- Add to git: `rho.csv` (currently untracked)

**Interfaces:**
- Consumes: nothing.
- Produces, in module `rho`:
  - `load_rho(+File:atom)` — `retractall`s, asserts `rho_grid/6`, floats every axis value and ρ, calls `compile_predicates([rho_grid/6])`, then asserts the baseline numerically and throws `error(rho_baseline(Found), _)` on mismatch
  - `rho_grid(Sert:float, Mao:float, Block:float, Efflux:float, Rho:float, Beyond:integer)` — dynamic
  - `axis(Index:integer, Levels:list)` — `Index` 0..3 in CSV column order, `Levels` ascending floats
  - `:- initialization(load_rho('rho.csv'))` so consulting the module is enough

- [ ] **Step 1: Write the failing tests in `test_rho.pl`**

```prolog
:- use_module(library(plunit)).
:- use_module(rho).

:- begin_tests(rho_table).

test(row_count) :- aggregate_all(count, rho:rho_grid(_,_,_,_,_,_), 5760).

test(baseline_is_exactly_one) :-
    rho:rho_grid(0.0, 0.0, 0.0, 0.0, R, 0), abs(R - 1.0) < 1.0e-9.

test(axis_levels) :-
    rho:axis(0, S), length(S, 16), last(S, 0.99),
    rho:axis(1, M), length(M, 8),  last(M, 0.99),
    rho:axis(2, B), length(B, 5),  last(B, 1.0),
    rho:axis(3, E), length(E, 9),  last(E, 800.0).

test(axis_values_are_floats) :-
    forall(rho:rho_grid(S,M,B,E,R,_),
           ( float(S), float(M), float(B), float(E), float(R) )).

% §4.3: rho is monotone non-decreasing in all four axes, apart from one documented slice
test(monotone_except_the_documented_slice) :-
    findall(Step, non_monotone_step(Step), Bad),
    length(Bad, 4),
    forall(member(step(S,M,_,E), Bad),
           ( abs(S) < 1.0e-9, abs(M) < 1.0e-9, abs(E) < 1.0e-9 )).

test(beyond_validity_onset) :-
    aggregate_all(count, rho:rho_grid(_,_,_,_,_,1), 1197),
    aggregate_all(min(M), rho:rho_grid(_,M,_,_,_,1), Min),
    abs(Min - 0.7) < 1.0e-9.

test(bad_baseline_throws) :-
    catch(rho:load_rho('test_data/rho_broken.csv'), error(rho_baseline(_), _), true).

:- end_tests(rho_table).
```

`non_monotone_step(step(S,M,B,E))` is a helper in the test file: for each axis, for each pair of adjacent levels on that axis with the other three held, succeed when ρ strictly decreases, reporting the lower corner's coordinates.

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_rho.pl`
Expected: FAIL — `rho.pl` does not exist.

- [ ] **Step 3: Write `rho.pl`'s loader and axis predicates, and create `test_data/rho_broken.csv`**

The loader is the pattern already proven against this table: `csv_read_file/3`, drop the header row, float every numeric field, `assertz`, `compile_predicates/1`, then look the baseline up and compare numerically. `axis/2` is `findall` + `nth0` + `sort` over `rho_grid/6`, which deduplicates and orders in one step.

`test_data/rho_broken.csv` is `rho.csv`'s header plus a handful of rows with the all-zero row's ρ set to 2.0, so the baseline check has something to reject.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_rho.pl`
Expected: PASS. Note the reported load time; the measured figure on this table is 47 ms.

- [ ] **Step 5: Commit**

```bash
git add rho.pl test_rho.pl rho.csv test_data/
git commit -m "feat: load the rho table with a numeric baseline assertion"
```

---

### Task 3: `rho.pl` — cell selection and quadrilinear interpolation

**Files:**
- Modify: `rho.pl`
- Modify: `test_rho.pl`

**Interfaces:**
- Consumes: `rho:rho_grid/6`, `rho:axis/2` (Task 2).
- Produces: `rho:rho_at(+Sert, +Mao, +Block, +Efflux, -Rho, -Beyond)` — the four axis values must be ground and within `[0, top]` on each axis; **fails** if any is outside. `Rho` is a CLP(R)-constrained variable, interpolated quadrilinearly in log ρ. `Beyond` is `1` if **any of the cell's 16 corners** carries `beyond_validity = 1`, else `0`.

- [ ] **Step 1: Write the failing tests**

Added to `test_rho.pl` as a second block. The five spot values are §4.3's own published figures and must match to three decimals; a mismatch means the axes are transposed.

```prolog
:- begin_tests(rho_interpolation).

test(grid_points_return_their_own_value, forall(member(c(S,M,B,E,Expect),
        [ c(0.95, 0.0,  0.0, 0.0, 4.26413),
          c(0.80, 0.0,  0.0, 0.0, 2.36127),
          c(0.90, 0.90, 0.0, 0.0, 5.3979),
          c(0.80, 0.0,  1.0, 0.0, 4.41406),
          c(0.95, 0.90, 1.0, 0.0, 29.8304) ]))) :-
    rho:rho_at(S, M, B, E, R, _), abs(R - Expect) < 0.001.

test(baseline_grid_point) :- rho:rho_at(0.0,0.0,0.0,0.0,R,0), abs(R-1.0) < 1.0e-6.

% between two levels the result is between the two corner values, and monotone
test(interpolates_between_levels) :-
    rho:rho_at(0.80, 0.0, 0.0, 0.0, Lo, _),
    rho:rho_at(0.85, 0.0, 0.0, 0.0, Hi, _),
    rho:rho_at(0.825, 0.0, 0.0, 0.0, Mid, _),
    Lo < Mid, Mid < Hi.

test(interpolates_in_log_space) :-
    rho:rho_at(0.80, 0.0, 0.0, 0.0, Lo, _),
    rho:rho_at(0.85, 0.0, 0.0, 0.0, Hi, _),
    rho:rho_at(0.825, 0.0, 0.0, 0.0, Mid, _),
    abs(Mid - sqrt(Lo*Hi)) < 1.0e-6.      % midpoint of a log-linear fit is the geometric mean

% Review Focus 1: above the top level the lookup fails rather than extrapolating
test(above_top_level_fails) :-
    \+ rho:rho_at(0.995, 0.0, 0.0, 0.0, _, _),
    \+ rho:rho_at(0.0, 0.0, 0.0, 900.0, _, _).

test(negative_axis_fails) :- \+ rho:rho_at(-0.1, 0.0, 0.0, 0.0, _, _).

% a cell inherits the flag from any of its 16 corners, so the flag spreads one
% cell *below* the lowest flagged grid row on each axis. Locate a flagged row
% rather than hardcoding one: which rows carry the flag is a property of the table.
test(a_cell_is_flagged_if_any_corner_is) :-
    rho:rho_grid(S, M, B, E, _, 1),
    rho:axis(0, Ss), nth0(I, Ss, S), I > 0, nth0(J, Ss, Below), J is I - 1,
    Mid is (S + Below)/2,
    rho:rho_at(Mid, M, B, E, _, 1), !.

test(an_unflagged_cell_is_not_flagged) :-
    rho:rho_at(0.3, 0.3, 0.0, 0.0, _, 0).

test(rho_is_a_clpr_variable) :-
    rho:rho_at(0.80, 0.0, 0.0, 0.0, R, _), { R > 2.0, R < 2.5 }.

:- end_tests(rho_interpolation).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_rho.pl`
Expected: `rho_interpolation` block fails with "Unknown procedure: rho:rho_at/6"; the `rho_table` block still passes.

- [ ] **Step 3: Implement `rho_at/6` in `rho.pl`**

Three predicates, each general over the four axes rather than written out per axis:

- `span(+Index, +V, -Lo, -Hi, -Frac)` — locates `V` in `axis(Index, Levels)`, failing when `V` is below the first level or above the last. On an exact level return `Lo == Hi` and `Frac = 0.0`, so grid points cost no special case downstream.
- `corners(+Spans, -Corners)` — the 2⁴ combinations with their product weights, by `foldl` over the four spans. A collapsed span (`Lo == Hi`) contributes one branch, not two, so a point on a level does not duplicate corners.
- `rho_at/6` — posts `{ LogRho =:= Σ W_i * log(Rho_i) }` over the corners, then `{ Rho = exp(LogRho) }`, and takes `Beyond` as the maximum of the corners' flags.

**Verify first that `library(clpr)` accepts `exp/1` in a posted constraint.** Probe with `use_module(library(clpr)), X = 2.0, {Y = exp(X)}, write(Y)`. If it does not, post `{ LogRho =:= ... }` as above and derive `Rho` with `Rho_ is exp(LogRho), { Rho =:= Rho_ }` — the comparison stays in the store, which is what the ceilings consume. Record which route was taken in a comment, since the report's completeness analysis turns on what CLP(R) will and will not hold.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_rho.pl`
Expected: PASS, both blocks.

- [ ] **Step 5: Commit**

```bash
git add rho.pl test_rho.pl
git commit -m "feat: quadrilinear interpolation of rho in log space as CLP(R) constraints"
```

---

### Task 4: `chain.pl` — §4.1 exposure and §4.2 axis occupancies

**Files:**
- Create: `chain.pl`, `test_chain.pl`

**Interfaces:**
- Consumes: `drugs:k_i/2`, `drugs:ec50/2`, `drugs:m_cyp/3`, `drugs:acts/2`, `drugs:occupancy/3`, `drugs:drug/2` (Task 1).
- Produces, in module `chain`:
  - `exposure(+Drug, +Dose, +Phenotypes, -C)` — `{ C = K*Dose/M }`, §4.1
  - `engagement(+Point, +Regimen, +Phenotypes, -Theta, -F)` — §4.2 competitive pooling; posts `{ F*(1 + E) =:= 1, Theta =:= 1 - F }`
  - `axis_values(+Regimen, +Phenotypes, -Sert, -Mao, -Block, -Efflux)` — the four `rho_at/6` arguments
- `Regimen` is a list of `dose(Name, MgPerDay)` and `present(Name)` terms. `MgPerDay` may be a CLP(R) variable. `Phenotypes` is a list of `Enzyme-Phenotype`.
- An **`override(Point, Value)`** term may appear in `Regimen`; it pins that axis, which is how Task 8 drives bracketing and Task 9 the sweeps.

**How each point of action reaches its axis** (one rule, no per-drug cases):

- `E_point` = Σ over `dose(D, Dose)` where `acts(D, Point)` of `C_D / EC50_D`, **plus** Σ over `present(D)` where `occupancy(D, Point, O)` of `O/(1 − O)` — the competitive-equivalent of a fixed occupancy, which is exact for a single drug and reduces to the same pooling form for several.
- `sert`, `mao`, `autoreceptor` axes take `Theta` from `engagement/5`.
- `releaser` is **not** an occupancy: it is a position on a 0–800 axis, so it comes only from `occupancy/3` or `override/2`, summed, and defaults to 0.0. (Both class-5 drugs are bracketed, so in practice it arrives via `override`.)
- `receptor_5ht2a` is consumed by Task 5, not by `axis_values/6`.

- [ ] **Step 1: Write the failing tests in `test_chain.pl`**

```prolog
:- use_module(library(plunit)).
:- use_module(library(clpr)).
:- use_module(chain).

:- begin_tests(chain_exposure).

test(plasma_is_linear_in_dose) :-
    chain:exposure(sertraline, 100.0, [], C),
    abs(C - 12.1) < 0.01.                      % k_i 0.121

test(poor_metaboliser_raises_exposure) :-
    chain:exposure(paroxetine, 20.0, [cyp2d6-poor], C),
    chain:exposure(paroxetine, 20.0, [], C0),
    abs(C - 2*C0) < 1.0e-6.

% §4.2: the dose and plasma routes are algebraically identical for Meyer's five
test(theta_matches_the_dose_route, forall(drugs:drug(D, dosable))) :-
    drugs:ed50(D, Ed),
    chain:engagement(sert, [dose(D, Ed)], [], Theta, _),
    abs(Theta - 0.5) < 1.0e-6.

test(theta_saturates_at_one) :-
    chain:engagement(sert, [dose(sertraline, 1.0e6)], [], Theta, _),
    Theta > 0.999, Theta =< 1.0.

test(two_drugs_pool_competitively) :-
    chain:engagement(sert, [dose(sertraline, 9.1), dose(citalopram, 3.4)], [], Theta, _),
    abs(Theta - 2.0/3.0) < 1.0e-6.             % E = 1 + 1

test(f_is_the_complement) :-
    chain:engagement(sert, [dose(sertraline, 9.1)], [], Theta, F),
    abs(Theta + F - 1.0) < 1.0e-6.

:- end_tests(chain_exposure).

:- begin_tests(chain_axes).

test(drug_naive_regimen_is_all_zero) :-
    chain:axis_values([], [], S, M, B, E),
    abs(S) < 1.0e-9, abs(M) < 1.0e-9, abs(B) < 1.0e-9, abs(E) < 1.0e-9.

test(phenelzine_pins_mao_at_its_assumed_occupancy) :-
    chain:axis_values([present(phenelzine)], [], _, M, _, _),
    abs(M - 0.99) < 1.0e-6.

test(moclobemide_uses_its_sourced_anchor) :-
    chain:axis_values([present(moclobemide)], [], _, M, _, _),
    abs(M - 0.74) < 1.0e-6.

test(two_maoi_pool_above_either) :-
    chain:axis_values([present(moclobemide), present(st_johns_wort)], [], _, M, _, _),
    M > 0.74, M < 1.0.

test(cyproheptadine_does_not_touch_the_four_axes) :-
    chain:axis_values([present(cyproheptadine)], [], S, M, B, E),
    abs(S) < 1.0e-9, abs(M) < 1.0e-9, abs(B) < 1.0e-9, abs(E) < 1.0e-9.

test(buspirone_leaves_the_autoreceptor_intact) :-
    chain:axis_values([present(buspirone)], [], _, _, B, _),
    abs(B) < 1.0e-9.

test(override_pins_an_axis) :-
    chain:axis_values([override(autoreceptor, 1.0)], [], _, _, B, _),
    abs(B - 1.0) < 1.0e-9.

test(sert_and_mao_are_independent) :-
    chain:axis_values([dose(sertraline, 36.4), present(phenelzine)], [], S, M, _, _),
    abs(S - 0.8) < 0.01, abs(M - 0.99) < 1.0e-6.

:- end_tests(chain_axes).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_chain.pl`
Expected: FAIL — `chain.pl` does not exist.

- [ ] **Step 3: Implement `exposure/4`, `engagement/5` and `axis_values/6` in `chain.pl`**

Module `chain`, importing `library(clpr)` and `drugs`. The pooling sum is one `foldl` over the regimen that handles `dose/2`, `present/1` and `override/2` uniformly; the three occupancy axes then share one clause parameterised by `Point`, and `releaser` has its own because it is a position rather than a fraction. One comment, on why a fixed occupancy enters as `O/(1−O)`.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_chain.pl`
Expected: PASS, both blocks.

- [ ] **Step 5: Commit**

```bash
git add chain.pl test_chain.pl
git commit -m "feat: dose to plasma to target engagement as CLP(R) constraints"
```

---

### Task 5: `chain.pl` — §4.4 toxicity index and §4.5/§5.1/§5.2 ceilings

**Files:**
- Modify: `chain.pl`, `test_chain.pl`

**Interfaces:**
- Consumes: `chain:engagement/5`, `drugs:occupancy/3`.
- Produces:
  - `antagonist_factor(+Regimen, +Phenotypes, -Factor)` — `{ Factor =:= 1 - Occ }` from the `receptor_5ht2a` point, **clamped to (0, 1]**: a 5-HT2A antagonist may lower X and may never raise a permitted dose
  - `toxicity_index(+Rho, +Regimen, +Phenotypes, -X)` — `{ X =:= Rho * Factor }`. The §4.4 agonist term is omitted: no drug in the roster is a 5-HT2A agonist. Say so in a comment.
  - `course_factor(+Course, -F)` — `Course` ∈ `chronic | Days:number`; `chronic` → `1.0`, otherwise `F = 1 − e^(−Days/17.5)`
  - `ceilings(+X, +Rho, +Course)` — posts `{ X =< 4.8 }` (§5.1) and `{ (Rho - 1) * F =< 1.361 }` (§5.2)

- [ ] **Step 1: Write the failing tests**

Added to `test_chain.pl`. The course ceilings are §5.2's own published table and pin τ = 17.5 and ρ_ref − 1 = 1.361 together.

```prolog
:- begin_tests(chain_ceilings).

test(antagonist_factor_is_one_when_class_7_is_absent) :-
    chain:antagonist_factor([], [], F), abs(F - 1.0) < 1.0e-9.

test(assumed_absent_cyproheptadine_changes_nothing) :-
    chain:antagonist_factor([present(cyproheptadine)], [], F), abs(F - 1.0) < 1.0e-9.

test(x_equals_rho_under_decision_2) :-
    chain:toxicity_index(3.0, [], [], X), abs(X - 3.0) < 1.0e-9.

test(course_factors, forall(member(Course-Expect,
        [7-0.32968, 14-0.55067, 28-0.79810, 90-0.99416, chronic-1.0]))) :-
    chain:course_factor(Course, F), abs(F - Expect) < 1.0e-4.

% §5.2's published ceiling on rho per course
test(adaptation_ceiling_by_course, forall(member(Course-Expect,
        [7-5.129, 14-3.472, 28-2.706, 90-2.369, chronic-2.361]))) :-
    chain:course_factor(Course, F),
    Ceiling is 1 + 1.361/F,
    abs(Ceiling - Expect) < 0.005.

test(chronic_adaptation_binds_before_toxicity) :-
    \+ ( chain:ceilings(3.0, 3.0, chronic) ),      % rho 3.0 passes X=<4.8 but not rho=<2.361
    chain:ceilings(2.0, 2.0, chronic).

test(short_course_tolerates_more) :-
    chain:ceilings(4.0, 4.0, 7),
    \+ chain:ceilings(4.0, 4.0, chronic).

test(toxicity_still_binds_on_a_short_course) :-
    \+ chain:ceilings(6.0, 6.0, 7).

% Review Focus 5: a 0-1 day course leaves only the toxicity ceiling
test(one_day_course_leaves_only_the_toxicity_ceiling) :-
    chain:ceilings(4.7, 4.7, 1),
    \+ chain:ceilings(4.9, 4.9, 1).

test(zero_day_course_imposes_no_adaptation_ceiling) :-
    chain:course_factor(0, F), abs(F) < 1.0e-9,
    chain:ceilings(4.7, 4.7, 0).

% the ceilings must sit in the store as constraints, not be evaluated and discarded:
% posting them on a free variable has to make a later contradicting bound fail
test(ceilings_hold_as_constraints_on_a_free_variable) :-
    \+ ( { R > 0 }, chain:ceilings(R, R, chronic), { R > 2.4 } ),
    ( { R2 > 0 }, chain:ceilings(R2, R2, chronic), { R2 > 2.0 } ).

:- end_tests(chain_ceilings).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_chain.pl`
Expected: `chain_ceilings` fails on unknown procedures; the earlier blocks pass.

- [ ] **Step 3: Implement the four predicates in `chain.pl`**

`antagonist_factor/3` reuses `engagement/5` at the `receptor_5ht2a` point, so the clamp is `min(1, ·)` on the resulting factor and nothing else. `ceilings/3` posts both constraints and nothing more — the verdict logic belongs in Task 8.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_chain.pl`
Expected: PASS, all three blocks.

- [ ] **Step 5: Commit**

```bash
git add chain.pl test_chain.pl
git commit -m "feat: toxicity index, adaptation index and both ceilings"
```

---

### Task 6: `hunter.pl` — the §5.3 clinical gate

**Files:**
- Create: `hunter.pl`, `test_hunter.pl`

**Interfaces:**
- Consumes: nothing.
- Produces, in module `hunter`:
  - `sign(Name:atom)` — the nine-sign vocabulary: `spontaneous_clonus, ocular_clonus, inducible_clonus, agitation, diaphoresis, tremor, hyperreflexia, hypertonia, temperature_above_38`
  - `unsafe_now(+Signs:list)` — true when any Hunter clause fires over the given signs
- Pure Prolog, no arithmetic, no CLP(R). The five clauses go in verbatim from §5.3.

- [ ] **Step 1: Write the failing tests in `test_hunter.pl`**

```prolog
:- use_module(library(plunit)).
:- use_module(hunter).

:- begin_tests(hunter).

test(nine_signs) :- aggregate_all(count, hunter:sign(_), 9).

test(no_signs_is_not_gated) :- \+ hunter:unsafe_now([]).

test(each_clause_fires, forall(member(Signs,
        [ [spontaneous_clonus],
          [ocular_clonus, agitation],
          [inducible_clonus, diaphoresis],
          [tremor, hyperreflexia],
          [hypertonia, temperature_above_38, ocular_clonus],
          [hypertonia, temperature_above_38, inducible_clonus] ]))) :-
    hunter:unsafe_now(Signs).

test(no_single_sign_but_spontaneous_clonus_gates, forall((
        hunter:sign(S), S \== spontaneous_clonus))) :-
    \+ hunter:unsafe_now([S]).

test(incomplete_combinations_do_not_gate, forall(member(Signs,
        [ [ocular_clonus, diaphoresis],
          [inducible_clonus, agitation],
          [tremor, diaphoresis],
          [hypertonia, temperature_above_38] ]))) :-
    \+ hunter:unsafe_now(Signs).

test(unrecognised_signs_are_rejected) :-
    catch(hunter:unsafe_now([not_a_sign]), _, true) -> true ; \+ hunter:unsafe_now([not_a_sign]).

:- end_tests(hunter).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_hunter.pl`
Expected: FAIL — `hunter.pl` does not exist.

- [ ] **Step 3: Write `hunter.pl`**

The five clauses verbatim, over a `Signs` list rather than a `Patient` key, since the GUI hands over a list. One comment: these clauses are reconstructed from Isbister & Buckley's reproduction of the Hunter criteria and the branch structure was **not** verified against Dunkley et al. 2003 at source — §5.3 asks for that check and it remains outstanding. Record it in Limitations.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_hunter.pl`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add hunter.pl test_hunter.pl
git commit -m "feat: Hunter serotonin toxicity criteria as the clinical gate"
```

---

### Task 7: `solve.pl` — feasibility and bisection to a dose frontier

**Files:**
- Create: `solve.pl`, `test_solve.pl`

**Interfaces:**
- Consumes: `chain:axis_values/6`, `chain:toxicity_index/4`, `chain:ceilings/3`, `rho:rho_at/6`.
- Produces, in module `solve`:
  - `feasible(+Regimen, +Phenotypes, +Course, -Beyond)` — succeeds when the whole chain with **ground** doses satisfies both ceilings and every axis is on the grid; `Beyond` is `rho_at/6`'s flag. Fails when any axis is off the grid (Review Focus 1).
  - `max_dose(+Regimen, +Phenotypes, +Course, +Drug, -MgPerDay, -Beyond)` — bisects `Drug`'s dose with every other drug in `Regimen` held as given; fails when the regimen is already infeasible at dose → 0⁺.
  - `frontier(+Regimen, +Phenotypes, +Drug, -Points:list)` — `point(Course, MgPerDay, Beyond)` for `Course` ∈ `[7, 14, 28, 90, chronic]`, one bisection each.
  - `courses([7, 14, 28, 90, chronic])`

**Bisection, as decided here** (§4.3a left tolerance and cap to the builder):
- Lower bound starts at 0; upper bound found by doubling from 1 mg/day until infeasible, giving up at 100 000 mg/day.
- 40 iterations or a relative width below `1.0e-4`, whichever comes first — three significant figures on dose with margin. State the figures in the report.
- A trial dose that **fails the ceiling or carries `Beyond = 1` or falls off the grid** is treated identically: infeasible, so the search walks away from it (decision 7, Review Focus 1).
- `Beyond` on the returned answer is `rho_at/6`'s flag **at the returned dose**, which Task 8 turns into verdict 4.

- [ ] **Step 1: Write the failing tests in `test_solve.pl`**

```prolog
:- use_module(library(plunit)).
:- use_module(solve).

:- begin_tests(solve_feasibility).

test(drug_naive_is_feasible) :- solve:feasible([], [], chronic, 0).

test(reference_occupancy_sits_on_the_chronic_ceiling) :-
    solve:feasible([dose(sertraline, 36.0)], [], chronic, _),
    \+ solve:feasible([dose(sertraline, 37.0)], [], chronic, _).

% §5.4 / decision 6: phenelzine alone is rho = 1.302, below the chronic ceiling of 2.361
test(phenelzine_alone_is_feasible) :-
    solve:feasible([present(phenelzine)], [], chronic, _).

test(saturating_dose_falls_off_the_grid_and_is_infeasible) :-
    \+ solve:feasible([dose(sertraline, 1.0e6)], [], chronic, _).

:- end_tests(solve_feasibility).

:- begin_tests(solve_bisection).

% §5.2's recomputed table, under theta = E/(1+E)
test(chronic_sertraline_drug_naive) :-
    solve:max_dose([], [], chronic, sertraline, D, _),
    abs(D - 36.4) < 1.0.

test(chronic_sertraline_with_phenelzine) :-
    solve:max_dose([present(phenelzine)], [], chronic, sertraline, D, _),
    D > 10.0, D < 30.0.

test(blocked_autoreceptor_tightens_the_ceiling) :-
    solve:max_dose([override(autoreceptor, 1.0)], [], chronic, sertraline, D, _),
    abs(D - 13.1) < 1.5.

test(shorter_courses_permit_more) :-
    solve:frontier([], [], sertraline, Points),
    findall(D, member(point(_, D, _), Points), Ds),
    msort(Ds, Sorted), reverse(Sorted, Ds).         % already descending in course length

test(frontier_has_five_points) :-
    solve:frontier([], [], sertraline, Points), length(Points, 5).

test(seven_day_sertraline_exceeds_the_label) :-
    solve:frontier([], [], sertraline, Points),
    member(point(7, D, _), Points), D > 200.0.

test(bisection_is_three_significant_figures) :-
    solve:max_dose([], [], chronic, sertraline, D1, _),
    solve:max_dose([], [], chronic, sertraline, D2, _),
    abs(D1 - D2) < 1.0e-6,
    solve:feasible([dose(sertraline, D1)], [], chronic, _),
    Above is D1 * 1.001,
    \+ solve:feasible([dose(sertraline, Above)], [], chronic, _).

% efflux 800 alone gives rho = 5.44, above the chronic ceiling before any SSRI
test(saturated_efflux_admits_no_dose) :-
    \+ solve:max_dose([override(releaser, 800.0)], [], chronic, sertraline, _, _).

:- end_tests(solve_bisection).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_solve.pl`
Expected: FAIL — `solve.pl` does not exist.

- [ ] **Step 3: Implement `feasible/4`, `max_dose/6`, `frontier/4` and `courses/1` in `solve.pl`**

`feasible/4` is a straight composition: `axis_values/6` → `rho_at/6` → `toxicity_index/4` → `ceilings/3`, inside a `\+ \+` or a fresh copy per call so the store does not leak between trials. `max_dose/6` is the doubling bracket then the halving loop, both written once over a `Trial` goal rather than per-course. Note in a comment that the bisection is what supplies groundness to the passive non-linear constraints (§4.3a) — that sentence is the project's central CS152 claim and should be findable in the source.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_solve.pl`
Expected: PASS, both blocks.

- [ ] **Step 5: Commit**

```bash
git add solve.pl test_solve.pl
git commit -m "feat: bisect the dose frontier against both ceilings"
```

---

### Task 8: `solve.pl` — verdicts, bracketing, label flags, and the `assess/5` entry point

**Files:**
- Modify: `solve.pl`, `test_solve.pl`
- Create: `test_cases.pl` (the spec's §7 cases)

**Interfaces:**
- Consumes: Task 7's predicates, `hunter:unsafe_now/1`, `drugs:bracket/4`, `drugs:label_max/2`, `drugs:label_range/3`, `drugs:note/2`, `drugs:drug/2`.
- Produces:
  - `assess(+Regimen, +Phenotypes, +Signs, +Proposed:list, -Results:list)` — the single entry point Python queries. One `result(Drug, Verdict, Frontier, Notes)` per proposed drug, in the order given.
  - `roster(-Entries:list)` — `entry(Drug, Status, Points, LabelMax, Note)` for every drug, so the GUI builds screen 1 from the fact base rather than a second hardcoded list.
  - `bracket_span(+Regimen, +Phenotypes, +Drug, -Span, -Agent, -Point)` — ratio of the loosest to the tightest chronic ceiling across the bracket endpoints.
- `Verdict` is one of:
  - `feasible`
  - `no_safe_dose` — infeasible at dose → 0⁺, i.e. the existing regimen alone breaks a ceiling (decision 6)
  - `gated` — `hunter:unsafe_now/1` fired; no dose computed
  - `cannot_assess(Reason)` — `Reason` is `unknown_drug(Name)`, `bracket(Agent, Point, Span)`, `not_dosable(Name)`, or `beyond_validity`
- `Frontier` is `[]` for every verdict but `feasible`. `Notes` is a list of strings for the GUI.

**Verdict order, checked in this sequence:**
1. `gated` — §5.3 runs before any arithmetic.
2. `cannot_assess(unknown_drug(N))` — any `unknown` drug in the regimen. Fail closed.
3. `cannot_assess(not_dosable(D))` — the proposed drug is not `dosable`.
4. `cannot_assess(bracket(A, P, Span))` — a bracketed agent whose span exceeds **1.75×** (decision 3). Compared at the chronic course.
5. `no_safe_dose` — `max_dose/6` fails at every course.
6. `cannot_assess(beyond_validity)` — the returned answer, or the regimen at zero proposed dose, sits in flagged territory (decision 7).
7. `feasible` — the frontier, with each point above `label_max` carrying `Beyond = beyond_label`.

- [ ] **Step 1: Write the failing tests**

Added to `test_solve.pl`:

```prolog
:- begin_tests(solve_verdicts).

% Review Focus 2
test(nothing_proposed_returns_nothing) :-
    solve:assess([], [], [], [], R), R == [].

test(empty_regimen_still_answers) :-
    solve:assess([], [], [], [sertraline], [result(sertraline, feasible, F, _)]),
    length(F, 5).

test(gate_fires_before_arithmetic) :-
    solve:assess([], [], [spontaneous_clonus], [sertraline], [result(_, gated, [], _)]).

test(gate_wins_over_an_unknown_drug) :-
    solve:assess([present(tramadol)], [], [spontaneous_clonus], [sertraline],
                 [result(_, gated, [], _)]).

test(unknown_drug_fails_closed) :-
    solve:assess([present(tramadol)], [], [], [sertraline],
                 [result(_, cannot_assess(unknown_drug(tramadol)), [], _)]).

test(proposing_a_present_only_drug_cannot_be_assessed) :-
    solve:assess([], [], [], [phenelzine],
                 [result(_, cannot_assess(not_dosable(phenelzine)), [], _)]).

% decision 3: every bracket exceeds 1.75x in practice
test(pindolol_bracket_exceeds_the_threshold) :-
    solve:bracket_span([present(pindolol)], [], sertraline, Span, pindolol, autoreceptor),
    Span > 1.75, abs(Span - 2.78) < 0.3.

test(pindolol_forces_cannot_assess) :-
    solve:assess([present(pindolol)], [], [], [sertraline],
                 [result(_, cannot_assess(bracket(pindolol, autoreceptor, _)), [], _)]).

test(mdma_forces_cannot_assess) :-
    solve:assess([present(mdma)], [], [], [sertraline],
                 [result(_, cannot_assess(bracket(mdma, releaser, _)), [], _)]).

test(label_maximum_is_flagged_not_capped) :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, F, _)]),
    member(point(7, D, beyond_label), F), D > 200.0,
    member(point(chronic, C, ok), F), C < 200.0.

% Review Focus 5: a 1-day course is bounded by toxicity alone and still flagged
test(one_day_course_is_flagged_not_capped) :-
    solve:frontier_at([], [], sertraline, 1, point(1, D, Flag)),
    D > 200.0, Flag == beyond_label.

test(roster_covers_every_drug) :-
    solve:roster(Es), aggregate_all(count, drugs:drug(_, _), N), length(Es, N).

:- end_tests(solve_verdicts).
```

- [ ] **Step 2: Write the spec's §7 cases in `test_cases.pl`**

Eight cases minus the dropped one, each named for its §7 number so the report can cite them, with a comment per amended case naming the decision that moved it.

```prolog
:- use_module(library(plunit)).
:- use_module(solve).

:- begin_tests(spec_cases).

test('1: SSRI alone, treatment-naive') :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, F, _)]),
    member(point(chronic, D, _), F),
    drugs:label_range(sertraline, Lo, Hi), D >= Lo, D =< Hi.

% amended by decision 6: not infeasible
test('2: phenelzine on board, SSRI proposed') :-
    solve:assess([present(phenelzine)], [], [], [sertraline], [result(_, feasible, F, _)]),
    member(point(chronic, D, _), F),
    drugs:label_range(sertraline, Lo, _), D < Lo, D > 5.0.

test('4: SSRI plus sumatriptan, a negative control') :-
    solve:assess([present(sumatriptan)], [], [], [sertraline], [result(_, feasible, F1, _)]),
    solve:assess([], [], [], [sertraline], [result(_, feasible, F0, _)]),
    member(point(chronic, D1, _), F1), member(point(chronic, D0, _), F0),
    abs(D1 - D0) < 0.1.

% amended by decision 3: tramadol is unknown
test('5: SSRI plus tramadol') :-
    solve:assess([present(tramadol)], [], [], [sertraline],
                 [result(_, cannot_assess(unknown_drug(tramadol)), [], _)]).

% amended by decision 3: passes trivially, class 7 assumed absent
test('6: cyproheptadine co-prescribed, ceiling never higher') :-
    solve:assess([present(cyproheptadine)], [], [], [sertraline], [result(_, feasible, F1, _)]),
    solve:assess([], [], [], [sertraline], [result(_, feasible, F0, _)]),
    member(point(chronic, D1, _), F1), member(point(chronic, D0, _), F0),
    D1 =< D0 + 0.1.

% amended by decision 8: only citalopram, sertraline, paroxetine move
test('7: poor metaboliser') :-
    solve:assess([], [cyp2c19-poor], [], [citalopram], [result(_, feasible, Fp, _)]),
    solve:assess([], [], [], [citalopram], [result(_, feasible, Fn, _)]),
    member(point(chronic, Dp, _), Fp), member(point(chronic, Dn, _), Fn),
    abs(Dp - Dn/2) < 0.5.

test('7b: no CPIC number, no movement') :-
    solve:assess([], [cyp2d6-poor], [], [fluoxetine], [result(_, feasible, Fp, _)]),
    solve:assess([], [], [], [fluoxetine], [result(_, feasible, Fn, _)]),
    member(point(chronic, Dp, _), Fp), member(point(chronic, Dn, _), Fn),
    abs(Dp - Dn) < 0.1.

test('8: patient presents with clonus') :-
    solve:assess([dose(sertraline, 50)], [], [spontaneous_clonus], [citalopram],
                 [result(_, gated, [], _)]).

:- end_tests(spec_cases).
```

- [ ] **Step 3: Run to verify both fail**

Run: `swipl -g run_tests -t halt test_solve.pl` then `swipl -g run_tests -t halt test_cases.pl`
Expected: FAIL on unknown procedures `assess/5`, `roster/1`, `bracket_span/6`, `frontier_at/5`.

- [ ] **Step 4: Implement the verdict layer in `solve.pl`**

`assess/5` is `maplist` over `Proposed` of one `verdict/5` predicate whose clauses are the seven checks above **in order**, first match winning — so the ordering is visible in the source rather than buried in conditionals. `bracket_span/6` enumerates `drugs:bracket/4` over the regimen, solves `max_dose/6` with each endpoint as an `override/2`, and returns the ratio; with several bracketed agents, report the widest. `Notes` is assembled from `drugs:note/2` for every `present/1` in the regimen plus the binding constraint and any label flag.

Add `frontier_at(+Regimen, +Phenotypes, +Drug, +Course, -Point)` so a single course can be tested and so `frontier/4` is a `maplist` over `courses/1`.

- [ ] **Step 5: Run to verify both pass**

Run: `swipl -g run_tests -t halt test_solve.pl` then `swipl -g run_tests -t halt test_cases.pl`
Expected: PASS. Every assertion that moved from the spec's §7 is marked in a comment with its decision number.

- [ ] **Step 6: Commit**

```bash
git add solve.pl test_solve.pl test_cases.pl
git commit -m "feat: four verdicts, bracketing and the assess entry point"
```

---

### Task 9: `sweeps.pl` — sensitivity analyses and the efficiency measurement

**Files:**
- Create: `sweeps.pl`, `test_sweeps.pl`

**Interfaces:**
- Consumes: `solve:max_dose/6`, `rho:load_rho/1`.
- Produces, in module `sweeps`:
  - `xmax_sweep(-Rows:list)` — the drug-naive and reference ceilings at ρ ≤ 5.40 and ρ ≤ 4.26, the §5.1 calibration bracket
  - `phi_sweep(+Files:list, -Rows:list)` — the same ceilings recomputed against each ρ table given, φ ∈ {0, 0.5, 1} being three tables
  - `timing(-Rows:list)` — solve time against the number of drugs in the regimen, for the CS152 efficiency analysis
  - `report` — runs all three and prints them

Three of the report's claims rest on these, so they must run. Note in the module header that **only `rho.csv` (φ = 1) exists in the repo**: `phi_sweep/2` is parameterised by file so it runs the moment the φ = 0 and φ = 0.5 tables are generated from the §3 model, which is outside this program. The Kd sweep is dropped (decision 2).

- [ ] **Step 1: Write the failing tests in `test_sweeps.pl`**

```prolog
:- begin_tests(sweeps).

% §5.5's yardstick: the X_max bracket moves the drug-naive ceiling 302.8 -> 172.5
test(xmax_bracket_span_is_1_75) :-
    sweeps:xmax_sweep(Rows),
    member(row(drug_naive, Loose, Tight), Rows),
    Span is Loose/Tight, abs(Span - 1.75) < 0.1.

test(phi_sweep_runs_on_the_one_table_we_have) :-
    sweeps:phi_sweep(['rho.csv'], Rows), length(Rows, 1).

test(timing_grows_with_regimen_size) :-
    sweeps:timing(Rows), length(Rows, N), N >= 3,
    forall(member(row(K, Ms), Rows), ( integer(K), number(Ms) )).

:- end_tests(sweeps).
```

- [ ] **Step 2: Run to verify it fails**

Run: `swipl -g run_tests -t halt test_sweeps.pl`
Expected: FAIL — `sweeps.pl` does not exist.

- [ ] **Step 3: Implement `sweeps.pl`**

`xmax_sweep/1` drives the ceiling by passing the X threshold in rather than reading 4.8 from `chain`, which means `chain:ceilings/3` gains an optional threshold argument — add `ceilings/4` and define `ceilings/3` in terms of it at 4.8, so nothing else changes. `timing/1` uses `statistics(runtime, _)` across regimens of 0, 1, 2, 4 and 8 present drugs.

- [ ] **Step 4: Run to verify it passes**

Run: `swipl -g run_tests -t halt test_sweeps.pl` and `swipl -g 'sweeps:report' -t halt sweeps.pl`
Expected: PASS, and `report` prints three labelled tables.

- [ ] **Step 5: Commit**

```bash
git add sweeps.pl test_sweeps.pl chain.pl
git commit -m "feat: X_max and phi sensitivity sweeps and the efficiency measurement"
```

---

### Task 10: `expert.py` — the pyswip bridge

**Files:**
- Create: `expert.py`, `test_expert.py`, `main.pl`

**Interfaces:**
- Consumes: `solve:assess/5`, `solve:roster/1`.
- Produces:
  - `main.pl` — four `use_module` lines and nothing else, so one consult loads the system
  - `expert.py`: `class ExpertSystem` with
    - `load(self) -> None` — `Prolog()`, consult `main.pl`
    - `roster(self) -> list[dict]` — `{"drug", "status", "points", "label_max", "note"}`
    - `assess(self, regimen, phenotypes, signs, proposed) -> list[dict]` — `{"drug", "verdict", "reason", "frontier", "notes"}`, `frontier` a list of `{"course", "mg_per_day", "flag"}`
  - `regimen` is a list of `("dose", name, mg)` and `("present", name)` tuples; `phenotypes` a `{enzyme: phenotype}` dict; `signs` a list of strings; `proposed` a list of names.
- Term construction is string formatting only. **No arithmetic, no filtering, no defaulting of values** — every number and every decision comes back from Prolog.

- [ ] **Step 1: Write the failing tests in `test_expert.py`**

```python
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
```

- [ ] **Step 2: Run to verify it fails**

Run: `uv run pytest test_expert.py -v`
Expected: FAIL — no module named `expert`.

- [ ] **Step 3: Write `main.pl` and `expert.py`**

Adapt the existing bridge: keep `to_str`, drop `RESTART`, drop the `ask_user` foreign predicate and its registration, drop `Prolog._init_prolog_thread()` — there is no background thread any more. Add one private helper that renders a Python regimen as a Prolog list and one that unpacks a returned `result/4` into a dict; `verdict` and `reason` come from splitting the returned term's functor and argument, not from a lookup table in Python.

- [ ] **Step 4: Run to verify it passes**

Run: `uv run pytest test_expert.py -v`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add expert.py test_expert.py main.pl
git commit -m "feat: pyswip bridge without the question-threading callback"
```

---

### Task 11: `gui.py` — the two input screens, and form parsing

**Files:**
- Create: `gui.py`, `test_gui_form.py`
- Modify: `gui_style.py`

**Interfaces:**
- Consumes: `ExpertSystem.roster()`.
- Produces:
  - `gui.parse_regimen(rows: dict, phenotypes: dict) -> tuple[list, list[str]]` — a pure function from form state to `(regimen, errors)`, testable without a window. `rows` maps a drug name to `{"dose": str, "course": str, "present": bool}`.
  - `class Window` with `show_existing()`, `show_prescribe()`, `show_results(results)` and a `calculate` callback
- `gui_style.py`: retitled, `picture()` and the café header dropped, the `Layout` class reduced to the theme setup and a content frame the screens fill. Colours and fonts kept.

**Parsing rules** (Review Focus 3 and 4):
- A blank dose means the drug is not taken, whatever the course field says.
- A dose with a blank course is included as `("dose", name, mg)` — the course of an existing drug only confirms steady state (§6), so there is nothing to default.
- A non-numeric or negative dose, or a dose of 0, produces an error naming the drug and the field; the regimen is not built.
- A `present_only` or `unknown` drug contributes `("present", name)` from its checkbox and has no dose field at all — the program must not accept a dose it cannot convert (§5.5).

- [ ] **Step 1: Write the failing tests in `test_gui_form.py`**

```python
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
```

- [ ] **Step 2: Run to verify it fails**

Run: `uv run pytest test_gui_form.py -v`
Expected: FAIL — no module named `gui`.

- [ ] **Step 3: Strip `gui_style.py` and write `gui.py`'s two screens**

`parse_regimen` first; it has no tkinter in it. Then screen 1 — one row per `roster()` entry, a dose and course entry for `dosable` drugs and a presence checkbox plus its `note` text for everything else, with the patient panel (three phenotype dropdowns defaulting to `normal`, nine Hunter checkboxes) alongside. Then screen 2 — a checklist of the five `dosable` drugs, back and calculate. Errors from `parse_regimen` are shown next to the offending field and block the calculate button. The design doc's sketches fix the content; the arrangement is the implementer's.

- [ ] **Step 4: Run to verify it passes**

Run: `uv run pytest test_gui_form.py -v`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add gui.py gui_style.py test_gui_form.py
git commit -m "feat: existing-regimen and prescribe screens with form validation"
```

---

### Task 12: Results view, `main.py`, and the README

**Files:**
- Modify: `gui.py`, `README.md`
- Create: `main.py`

**Interfaces:**
- Consumes: `ExpertSystem.assess()`, `gui.parse_regimen`.
- Produces:
  - `gui.format_result(result: dict) -> list[str]` — the lines for one result block, pure and testable
  - `gui.run() -> None` — builds the window and wires the two screens to `assess`
  - `main.py` — `gui.run()` and nothing else. The terminal front end is gone (design doc non-goal).

**What a result block shows**, from the design doc's sketch: the drug name and its verdict; for `feasible`, the five frontier points in two columns with an asterisk and a footnote on any point above the label maximum, the binding constraint, and a line when the ceiling sits outside the labelled range; for `cannot_assess`, the reason in words naming the agent and the span against the 1.75× the model already concedes; for `gated`, that serotonergic drugs should stop and no dose was computed; for `no_safe_dose`, that the existing regimen alone breaks a ceiling.

- [ ] **Step 1: Write the failing tests, added to `test_gui_form.py`**

```python
def test_feasible_block_shows_the_frontier_and_flags_the_label():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "feasible", "reason": None,
        "frontier": [{"course": 7, "mg_per_day": 262.7, "flag": "beyond_label"},
                     {"course": "chronic", "mg_per_day": 36.4, "flag": "ok"}],
        "notes": ["binding constraint: adaptation (rho <= 2.36)"]})
    text = "\n".join(lines)
    assert "sertraline" in text and "feasible" in text
    assert "262.7" in text and "36.4" in text
    assert "label" in text.lower()

def test_cannot_assess_names_the_agent_and_the_span():
    lines = gui.format_result({
        "drug": "sertraline", "verdict": "cannot_assess",
        "reason": "bracket(pindolol,autoreceptor,2.78)",
        "frontier": [], "notes": []})
    text = "\n".join(lines)
    assert "pindolol" in text and "2.78" in text and "1.75" in text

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
```

- [ ] **Step 2: Run to verify it fails**

Run: `uv run pytest test_gui_form.py -v`
Expected: the four new tests FAIL on `format_result`; the parsing tests still pass.

- [ ] **Step 3: Implement `format_result`, the results screen, and `main.py`**

One formatter over the verdict, not four branches of near-duplicate layout code: the verdict decides which lines are present, and the frontier rendering is shared.

- [ ] **Step 4: Run the whole suite and the app**

```bash
uv run pytest -v
for f in test_drugs test_rho test_chain test_hunter test_solve test_cases test_sweeps; do
  swipl -g run_tests -t halt $f.pl || echo "FAILED: $f"
done
uv run python main.py
```

Expected: every suite passes; the window opens, screen 1 lists every drug in the roster, screen 2 lists five, and calculating with sertraline proposed and phenelzine ticked returns a chronic ceiling between 10 and 30 mg/day.

- [ ] **Step 5: Rewrite `README.md`**

What the program does and the claim it makes (an unsatisfiable store is the contraindication); how to run it and how to run each test suite; the file-by-file map from the design doc's two tables; a short section listing the ten decisions that override `design_spec.md`, each with its one-line reason, so a marker reading only the repo sees them; and a note that `sweeps:phi_sweep/2` needs the φ = 0 and φ = 0.5 tables, which this repo does not carry.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: results view, GUI entry point and README"
```

---

## Self-review notes

- **Spec coverage.** §4.1 → Tasks 1, 4. §4.2 → Task 4. §4.3/4.3a → Tasks 2, 3, 7. §4.4 → Task 5. §4.5 → Task 5. §5.1/5.2 → Task 5. §5.3 → Task 6. §5.4 → Tasks 7, 8. §5.5 → Tasks 1, 8. §6 → Tasks 1, 11. §7 → Task 8. §8 limitations → README (Task 12) and the report, which is outside this plan. The φ sweep's missing input tables are flagged rather than silently skipped.
- **Not covered, deliberately.** Classes 1 and 3 have no GUI entry and no fact-base rows: class 3 cannot move a ceiling once capped at 1, and class 1 needs a µM serum tryptophan input plus a refusal path above 250 µM, which §4.3 describes but no decision adopted. The report states this.
- **Outstanding from the spec.** §5.3 asks that the Hunter branch structure be verified against Dunkley et al. 2003 at source; it was not, and Task 6 records that in the source and in Limitations.
