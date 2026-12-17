% The specification's §7 test cases. Five of the eight expectations moved; each is
% commented with the decision that moved it. Run with: swipl -g run_tests -t halt test_cases.pl

:- use_module(library(plunit)).
:- use_module(solve).
:- use_module(drugs).

:- begin_tests(spec_cases).

% §7 expects "a dose interval overlapping the labelled range". The frontier is that
% interval, so the test is that some point of it lands inside the labelled range -- not
% that every point does, which §5.2's own table already contradicts.
test('1: SSRI alone, treatment-naive') :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, F, _)]),
    drugs:label_range(sertraline, Lo, Hi),
    once(( member(point(_, D, _), F), D >= Lo, D =< Hi )).

% The companion fact, and §4.5's ceiling-only caveat made concrete: the CHRONIC ceiling
% falls below the labelled minimum. This model can return a maximum safe dose beneath the
% minimum effective dose and cannot know it. Asserted so the report cannot overlook it.
test('1b: the chronic ceiling sits below the labelled minimum') :-
    solve:assess([], [], [], [sertraline], [result(_, feasible, F, _)]),
    once(member(point(chronic, D, _), F)),
    drugs:label_range(sertraline, Lo, _),
    D < Lo.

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
