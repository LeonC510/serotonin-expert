% run with: swipl -g run_tests -t halt test_drugs.pl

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

% every present_only point is either held at a value or bracketed, never both, never neither
test(present_only_points_are_parameterised,
     forall((drugs:drug(D, present_only), drugs:acts(D, P)))) :-
    (   drugs:occupancy(D, P, _) -> \+ drugs:bracket(D, P, _, _)
    ;   drugs:bracket(D, P, _, _) ),
    drugs:provenance(D, P, _).

test(unknown_drugs_are_inert_in_the_fact_base) :-
    forall(drugs:drug(D, unknown),
           ( \+ drugs:acts(D, _), \+ drugs:occupancy(D, _, _), \+ drugs:bracket(D, _, _, _) )).

test(no_dose_mapping_for_non_dosable) :-
    forall(drugs:k_i(D, _), drugs:drug(D, dosable)).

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

:- begin_tests(drug_notes).

% The notes reach the results view, so they carry no model internals and no provenance:
% a prescriber cannot act on a citation or on the word "bracketed".
jargon("rho").          jargon("occupancy").   jargon("bracket").
jargon("unparameterised"). jargon("efflux").   jargon("sourced").
jargon("et al").        jargon("agonist").     jargon("SERT").
jargon("5-HT").         jargon("k_i").         jargon("cannot-assess").

test(notes_carry_no_jargon_or_provenance) :-
    forall(( note(Drug, Note), jargon(Word), sub_string(Note, _, _, _, Word) ),
           ( format("~w: ~w contains ~w~n", [Drug, Note, Word]), fail )).

:- end_tests(drug_notes).
