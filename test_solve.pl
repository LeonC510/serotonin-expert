% run with: swipl -g run_tests -t halt test_solve.pl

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
    once(member(point(7, D, _), Points)), D > 200.0.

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
    once(member(point(7, D, beyond_label), F)), D > 200.0,
    once(member(point(chronic, C, ok), F)), C < 200.0.

% Review Focus 5: a 1-day course is bounded by toxicity alone and still flagged
test(one_day_course_is_flagged_not_capped) :-
    solve:frontier_at([], [], sertraline, 1, point(1, D, Flag)),
    D > 200.0, Flag == beyond_label.

test(roster_covers_every_drug) :-
    solve:roster(Es), aggregate_all(count, drugs:drug(_, _), N), length(Es, N).

:- end_tests(solve_verdicts).
:- use_module(library(plunit)).
:- use_module(solve).

:- begin_tests(solve_offgrid_regimen).

% Review Focus 1, reached from the regimen rather than from the dose: two irreversible
% MAOIs pool to theta = 0.995, past the mao axis's top level of 0.99, so the regimen
% itself is off the grid. The program must decline rather than extrapolate.
test(two_irreversible_maoi_leave_the_grid) :-
    \+ solve:feasible([present(phenelzine), present(tranylcypromine)], [], chronic, _).

test(one_irreversible_maoi_is_on_the_grid) :-
    solve:feasible([present(phenelzine)], [], chronic, _).

test(leaving_the_grid_is_reported_as_no_safe_dose_not_a_number) :-
    solve:assess([present(phenelzine), present(tranylcypromine)], [], [], [sertraline],
                 [result(sertraline, no_safe_dose, [], _)]).

:- end_tests(solve_offgrid_regimen).

:- begin_tests(solve_notes).

% the label warning belongs to the flagged frontier point, which already carries it; a
% note repeating it printed the same sentence twice in the results view
test(notes_do_not_repeat_the_label_warning) :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, F, Notes)]),
    once(member(point(_, _, beyond_label), F)),
    forall(member(N, Notes), \+ sub_string(N, _, _, _, "label maximum")).

test(notes_name_the_binding_constraint) :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, _, Notes)]),
    once(( member(N, Notes), sub_string(N, _, _, _, "binding constraint") )).

:- end_tests(solve_notes).
