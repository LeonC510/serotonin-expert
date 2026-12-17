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
