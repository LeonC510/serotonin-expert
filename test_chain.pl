% run with: swipl -g run_tests -t halt test_chain.pl

:- use_module(library(plunit)).
:- use_module(library(clpr)).
:- use_module(chain).
:- use_module(drugs).

:- begin_tests(chain_exposure).

test(plasma_is_linear_in_dose) :-
    chain:exposure(sertraline, 100.0, [], C),
    abs(C - 12.1) < 0.01.                      % k_i 0.121

test(poor_metaboliser_raises_exposure) :-
    chain:exposure(paroxetine, 20.0, [cyp2d6-poor], C),
    chain:exposure(paroxetine, 20.0, [], C0),
    abs(C - 2*C0) < 1.0e-6.

% §4.2: the dose and plasma routes are algebraically identical for Meyer's five, since
% k_i was derived as EC50/ED50. The tolerance is set by k_i being tabulated to three
% decimals in §4.1, not by anything in the arithmetic.
test(theta_matches_the_dose_route, forall(drugs:drug(D, dosable))) :-
    drugs:ed50(D, Ed),
    chain:engagement(sert, [dose(D, Ed)], [], Theta, _),
    abs(Theta - 0.5) < 1.0e-3.

test(theta_saturates_at_one) :-
    chain:engagement(sert, [dose(sertraline, 1.0e6)], [], Theta, _),
    Theta > 0.999, Theta =< 1.0.

test(two_drugs_pool_competitively) :-
    chain:engagement(sert, [dose(sertraline, 9.1), dose(citalopram, 3.4)], [], Theta, _),
    abs(Theta - 2.0/3.0) < 1.0e-3.             % E = 1 + 1, to tabulated k_i precision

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

:- begin_tests(chain_binding).

% §5.2's central finding: for chronic courses adaptation is the tighter ceiling, and for
% short courses the toxicity ceiling of §5.1 takes over. A report that presents
% X_max = 4.8 as the centrepiece while every chronic answer comes from §5.2 has
% misdescribed its own program, so the program says which one bound.
test(adaptation_binds_at_the_chronic_end) :-
    chain:binding_constraint(chronic, Which, Ceiling),
    Which == adaptation, abs(Ceiling - 2.361) < 0.01.

test(toxicity_binds_at_seven_days) :-
    chain:binding_constraint(7, Which, Ceiling),
    Which == toxicity, abs(Ceiling - 4.8) < 1.0e-9.

test(twentyeight_days_is_adaptation_bound) :-
    chain:binding_constraint(28, adaptation, Ceiling),
    abs(Ceiling - 2.706) < 0.01.

% a course of zero days has an adaptation factor of zero; the ceiling must not divide by it
test(zero_day_course_does_not_divide_by_zero) :-
    chain:binding_constraint(0, toxicity, 4.8).

:- end_tests(chain_binding).
