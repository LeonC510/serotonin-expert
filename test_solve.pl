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
