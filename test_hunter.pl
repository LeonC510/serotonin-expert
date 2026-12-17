% run with: swipl -g run_tests -t halt test_hunter.pl

:- use_module(library(plunit)).
:- use_module(hunter).

:- begin_tests(hunter).

test(nine_signs) :- aggregate_all(count, hunter:sign(_), 9).

test(no_signs_is_not_gated) :- \+ hunter:unsafe_now([]).

test(each_clause_fires, forall(member(Signs,
        [ [spontaneous_clonus],
          [ocular_clonus, agitation],
          [ocular_clonus, diaphoresis],
          [inducible_clonus, agitation],
          [inducible_clonus, diaphoresis],
          [tremor, hyperreflexia],
          [hypertonia, temperature_above_38, ocular_clonus],
          [hypertonia, temperature_above_38, inducible_clonus] ]))) :-
    hunter:unsafe_now(Signs).

test(no_single_sign_but_spontaneous_clonus_gates, forall((
        hunter:sign(S), S \== spontaneous_clonus))) :-
    \+ hunter:unsafe_now([S]).

test(incomplete_combinations_do_not_gate, forall(member(Signs,
        [ [tremor, diaphoresis],
          [agitation, diaphoresis],
          [hypertonia, temperature_above_38] ]))) :-
    \+ hunter:unsafe_now(Signs).

% a misspelled sign that silently never gates is the dangerous failure, so it throws
test(unrecognised_signs_are_rejected, throws(error(domain_error(serotonin_sign, not_a_sign), _))) :-
    hunter:unsafe_now([not_a_sign]).

test(a_real_sign_beside_an_unrecognised_one_still_throws,
     throws(error(domain_error(serotonin_sign, _), _))) :-
    hunter:unsafe_now([spontaneous_clonus, not_a_sign]).

:- end_tests(hunter).
