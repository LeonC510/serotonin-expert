% §4.3a and §5.4: deciding the store, and searching for the maximum dose.
%
% CLP(R) holds the non-linear stages of the chain PASSIVE until an isolation axiom is
% met. With every dose given, the whole store activates and CLP(R) decides feasibility
% outright, infeasibility proof included — that is the forward mode. Solving for a
% maximum leaves the dose non-ground, so §4.2 and §4.4 never activate and the store
% cannot be decided. Bisection is what supplies the groundness: each trial dose is a
% number, the whole chain activates, and the solver does the substantive work. The
% search only decides where to look. This is the project's central claim.

:- module(solve, [ feasible/4, max_dose/6, frontier/4, frontier_at/5, courses/1 ]).

:- use_module(library(clpr)).
:- use_module(drugs).
:- use_module(chain).
:- use_module(rho).

courses([7, 14, 28, 90, chronic]).

% Bisection parameters (§4.3a left these to the builder). The relative tolerance gives
% three significant figures on dose with an order of magnitude to spare; the iteration
% cap is never the binding limit at this tolerance but bounds the worst case.
tolerance(1.0e-4).
iteration_cap(40).
dose_cap(100000.0).

%! feasible(+Regimen, +Phenotypes, +Course, -Beyond) is semidet.
%  The whole chain, with ground doses, against both ceilings. Fails if any axis value is
%  off the grid — theta saturates at 1 while the sert axis stops at 0.99, and
%  extrapolating there would return a confident wrong dose.
feasible(Regimen, Phenotypes, Course, Beyond) :-
    chain:axis_values(Regimen, Phenotypes, Sert, Mao, Blockade, Efflux),
    rho:rho_at(Sert, Mao, Blockade, Efflux, Rho, Beyond),
    chain:toxicity_index(Rho, Regimen, Phenotypes, X),
    chain:ceilings(X, Rho, Course).

% One trial of the search. A flagged cell is treated exactly like any other infeasible
% point, so bisection walks away from it (decision 7): the flag first appears at
% mao >= 0.7, so every irreversible-MAOI regimen crosses flagged cells while searching,
% and failing the whole search on that would turn most MAOI regimens into a non-answer.
admissible(Regimen, Phenotypes, Course, Drug, Dose) :-
    feasible([dose(Drug, Dose)|Regimen], Phenotypes, Course, 0).

%! max_dose(+Regimen, +Phenotypes, +Course, +Drug, -MgPerDay, -Beyond) is semidet.
%  The supremum of Drug's dose with every other drug held as given. Fails when the
%  regimen is already infeasible as the dose approaches zero, which per decision 6 is
%  what "no safe dose" means: the existing regimen alone breaks a ceiling.
max_dose(Regimen, Phenotypes, Course, Drug, MgPerDay, Beyond) :-
    admissible(Regimen, Phenotypes, Course, Drug, 0.0),
    upper_bound(Regimen, Phenotypes, Course, Drug, 1.0, Hi),
    iteration_cap(N),
    bisect(Regimen, Phenotypes, Course, Drug, 0.0, Hi, N, MgPerDay),
    once(feasible([dose(Drug, MgPerDay)|Regimen], Phenotypes, Course, Beyond)).

% Double until infeasible. This terminates because theta rises to 1 and runs off the
% sert axis, so no dose is admissible for ever; dose_cap only bounds a pathological case.
upper_bound(Regimen, Phenotypes, Course, Drug, Try, Hi) :-
    dose_cap(Cap),
    (   Try > Cap                                            -> Hi = Try
    ;   admissible(Regimen, Phenotypes, Course, Drug, Try)
    ->  Next is Try * 2, upper_bound(Regimen, Phenotypes, Course, Drug, Next, Hi)
    ;   Hi = Try ).

% Lo is always admissible, Hi never; the answer is returned as Lo, so it is always a
% dose the store accepts rather than one it merely nearly accepts.
bisect(Regimen, Phenotypes, Course, Drug, Lo, Hi, N, Dose) :-
    tolerance(Tol),
    (   ( N =< 0 ; Hi - Lo =< Tol * max(1.0, Hi) )
    ->  Dose = Lo
    ;   Mid is (Lo + Hi) / 2, N1 is N - 1,
        (   admissible(Regimen, Phenotypes, Course, Drug, Mid)
        ->  bisect(Regimen, Phenotypes, Course, Drug, Mid, Hi, N1, Dose)
        ;   bisect(Regimen, Phenotypes, Course, Drug, Lo, Mid, N1, Dose) ) ).

%! frontier_at(+Regimen, +Phenotypes, +Drug, +Course, -Point) is semidet.
frontier_at(Regimen, Phenotypes, Drug, Course, point(Course, MgPerDay, Beyond)) :-
    max_dose(Regimen, Phenotypes, Course, Drug, MgPerDay, Beyond).

%! frontier(+Regimen, +Phenotypes, +Drug, -Points) is det.
%  §5.4: the adaptation constraint makes dose and course trade off, so there is no single
%  maximum of both and the answer is a frontier — one bisection per course length.
frontier(Regimen, Phenotypes, Drug, Points) :-
    courses(Courses),
    findall(P, ( member(C, Courses),
                 frontier_at(Regimen, Phenotypes, Drug, C, P) ), Points).
