% §4.3a and §5.4: deciding the store, and searching for the maximum dose.
%
% CLP(R) holds the non-linear stages of the chain PASSIVE until an isolation axiom is
% met. With every dose given, the whole store activates and CLP(R) decides feasibility
% outright, infeasibility proof included — that is the forward mode. Solving for a
% maximum leaves the dose non-ground, so §4.2 and §4.4 never activate and the store
% cannot be decided. Bisection is what supplies the groundness: each trial dose is a
% number, the whole chain activates, and the solver does the substantive work. The
% search only decides where to look. This is the project's central claim.

:- module(solve, [ feasible/4, max_dose/6, frontier/4, frontier_at/5, courses/1,
                   assess/5, roster/1, bracket_span/6,
                   feasible/5, max_dose/7,
                   assess_json/5, roster_json/1 ]).

:- use_module(library(clpr)).
:- use_module(drugs).
:- use_module(chain).
:- use_module(rho).
:- use_module(hunter).
:- use_module(library(http/json)).
:- use_module(library(yall)).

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
    feasible(Regimen, Phenotypes, Course, 4.8, Beyond).

%! feasible(+Regimen, +Phenotypes, +Course, +XMax, -Beyond) is semidet.
%  XMax is a parameter so §5.1's calibration bracket can be swept (sweeps.pl).
feasible(Regimen, Phenotypes, Course, XMax, Beyond) :-
    chain:axis_values(Regimen, Phenotypes, Sert, Mao, Blockade, Efflux),
    rho:rho_at(Sert, Mao, Blockade, Efflux, Rho, Beyond),
    chain:toxicity_index(Rho, Regimen, Phenotypes, X),
    chain:ceilings(X, Rho, Course, XMax).

% One trial of the search. A flagged cell is treated exactly like any other infeasible
% point, so bisection walks away from it (decision 7): the flag first appears at
% mao >= 0.7, so every irreversible-MAOI regimen crosses flagged cells while searching,
% and failing the whole search on that would turn most MAOI regimens into a non-answer.
admissible(Regimen, Phenotypes, Course, Drug, XMax, Dose) :-
    feasible([dose(Drug, Dose)|Regimen], Phenotypes, Course, XMax, 0).

%! max_dose(+Regimen, +Phenotypes, +Course, +Drug, -MgPerDay, -Beyond) is semidet.
%  The supremum of Drug's dose with every other drug held as given. Fails when the
%  regimen is already infeasible as the dose approaches zero, which per decision 6 is
%  what "no safe dose" means: the existing regimen alone breaks a ceiling.
max_dose(Regimen, Phenotypes, Course, Drug, MgPerDay, Beyond) :-
    max_dose(Regimen, Phenotypes, Course, Drug, 4.8, MgPerDay, Beyond).

%! max_dose(+Regimen, +Phenotypes, +Course, +Drug, +XMax, -MgPerDay, -Beyond) is semidet.
max_dose(Regimen, Phenotypes, Course, Drug, XMax, MgPerDay, Beyond) :-
    admissible(Regimen, Phenotypes, Course, Drug, XMax, 0.0),
    upper_bound(Regimen, Phenotypes, Course, Drug, XMax, 1.0, Hi),
    iteration_cap(N),
    bisect(Regimen, Phenotypes, Course, Drug, XMax, 0.0, Hi, N, MgPerDay),
    once(feasible([dose(Drug, MgPerDay)|Regimen], Phenotypes, Course, XMax, Beyond)).

% Double until infeasible. This terminates because theta rises to 1 and runs off the
% sert axis, so no dose is admissible for ever; dose_cap only bounds a pathological case.
upper_bound(Regimen, Phenotypes, Course, Drug, XMax, Try, Hi) :-
    dose_cap(Cap),
    (   Try > Cap                                                  -> Hi = Try
    ;   admissible(Regimen, Phenotypes, Course, Drug, XMax, Try)
    ->  Next is Try * 2, upper_bound(Regimen, Phenotypes, Course, Drug, XMax, Next, Hi)
    ;   Hi = Try ).

% Lo is always admissible, Hi never; the answer is returned as Lo, so it is always a
% dose the store accepts rather than one it merely nearly accepts.
bisect(Regimen, Phenotypes, Course, Drug, XMax, Lo, Hi, N, Dose) :-
    tolerance(Tol),
    (   ( N =< 0 ; Hi - Lo =< Tol * max(1.0, Hi) )
    ->  Dose = Lo
    ;   Mid is (Lo + Hi) / 2, N1 is N - 1,
        (   admissible(Regimen, Phenotypes, Course, Drug, XMax, Mid)
        ->  bisect(Regimen, Phenotypes, Course, Drug, XMax, Mid, Hi, N1, Dose)
        ;   bisect(Regimen, Phenotypes, Course, Drug, XMax, Lo, Mid, N1, Dose) ) ).

%! frontier_at(+Regimen, +Phenotypes, +Drug, +Course, -Point) is semidet.
%  point(Course, MgPerDay, ok | beyond_label). Decision 9: a dose above the label maximum
%  is flagged, not capped — k_i is a therapeutic-range average that must not be
%  extrapolated to overdose, but the dose is not forbidden, and a capped number would
%  present itself as the constraint's answer.
frontier_at(Regimen, Phenotypes, Drug, Course, point(Course, MgPerDay, Flag)) :-
    max_dose(Regimen, Phenotypes, Course, Drug, MgPerDay, _),
    label_max(Drug, Max),
    ( MgPerDay > Max -> Flag = beyond_label ; Flag = ok ).

%! frontier(+Regimen, +Phenotypes, +Drug, -Points) is det.
%  §5.4: the adaptation constraint makes dose and course trade off, so there is no single
%  maximum of both and the answer is a frontier — one bisection per course length.
frontier(Regimen, Phenotypes, Drug, Points) :-
    courses(Courses),
    findall(P, ( member(C, Courses),
                 frontier_at(Regimen, Phenotypes, Drug, C, P) ), Points).

% --- §5.4 verdicts -------------------------------------------------------------------
% Four verdicts, never merged. Reporting "no safe dose" when the model simply cannot
% represent a drug asserts a contraindication the evidence does not support; returning a
% dose while quietly ignoring that drug is the dangerous failure.

% The span on the dose ceiling above which a bracketed assumption is not affordable.
% §5.5 offers the X_max calibration bracket as the yardstick for uncertainty the model
% already concedes; measured, that span is 1.75x.
bracket_threshold(1.75).

%! assess(+Regimen, +Phenotypes, +Signs, +Proposed, -Results) is det.
%  The single entry point. One result/4 per proposed drug, in the order given.
assess(Regimen, Phenotypes, Signs, Proposed, Results) :-
    maplist(assess_one(Regimen, Phenotypes, Signs), Proposed, Results).

% A drug that is both entered and proposed asks for its maximum TOTAL daily dose, so its
% entered dose is dropped before the search; pooling it with the trial dose would answer
% "how much more", while the results view presents the number as the drug's own maximum.
assess_one(Regimen, Phenotypes, Signs, Drug, result(Drug, Verdict, Frontier, Notes)) :-
    exclude(own_dose(Drug), Regimen, Rest),
    once(verdict(Rest, Phenotypes, Signs, Drug, Verdict, Frontier)),
    notes(Rest, Verdict, Frontier, Base),
    findall(N, superseded_note(Regimen, Drug, N), Extra),
    append(Extra, Base, Notes).

own_dose(Drug, dose(Drug, _)).

superseded_note(Regimen, Drug, note(none, Note)) :-
    memberchk(dose(Drug, Entered), Regimen),
    format(string(Note),
           "the dose above is the whole daily dose and replaces the ~w mg already entered",
           [Entered]).

% The seven checks, in order, first match winning. The order is the safety argument, so
% it is written as clause order rather than buried in nested conditionals.
verdict(_, _, Signs, _, gated, []) :-
    hunter:unsafe_now(Signs).
verdict(Regimen, _, _, _, cannot_assess(unknown_drug(Name)), []) :-
    member(present(Name), Regimen), drug(Name, unknown).
verdict(_, _, _, Drug, cannot_assess(not_dosable(Drug)), []) :-
    \+ drug(Drug, dosable).
verdict(Regimen, Phenotypes, _, Drug, cannot_assess(bracket(Agent, Point, Span)), []) :-
    bracket_span(Regimen, Phenotypes, Drug, Span, Agent, Point),
    span_exceeds_threshold(Span).

verdict(Regimen, Phenotypes, _, Drug, no_safe_dose, []) :-
    \+ ( courses(Cs), member(C, Cs),
         max_dose(Regimen, Phenotypes, C, Drug, _, _) ).
% Decision 7 checks the regimen at zero proposed dose only. The other half of that rule,
% "the returned answer sits in flagged territory", cannot fire: admissible/6 rejects a
% flagged trial, and bisect/9 returns a dose it has verified admissible, so the answer is
% unflagged by construction. Like the bracketing of decision 3, the machinery is correct
% and in practice only one of its two routes is ever taken — say so in the report rather
% than implying the model checks something it cannot reach.
verdict(Regimen, Phenotypes, _, Drug, cannot_assess(beyond_validity), []) :-
    feasible([dose(Drug, 0.0)|Regimen], Phenotypes, chronic, 1).
verdict(Regimen, Phenotypes, _, Drug, feasible, Frontier) :-
    frontier(Regimen, Phenotypes, Drug, Frontier).

%! bracket_span(+Regimen, +Phenotypes, +Drug, -Span, -Agent, -Point) is semidet.
%  How far the chronic ceiling moves across a bracketed agent's plausible interval.
%  Because rho is monotone non-decreasing in all four axes, two runs of the bisection
%  already specified give a true bracket -- no interval arithmetic is needed. With
%  several bracketed agents the widest span is reported.
bracket_span(Regimen, Phenotypes, Drug, Span, Agent, Point) :-
    findall(S-(A-P),
            ( member(present(A), Regimen),
              bracket(A, P, Lo, Hi),
              span_of(Regimen, Phenotypes, Drug, P, Lo, Hi, S) ),
            Spans),
    Spans \== [],
    % standard order of terms puts every number below every atom, so an unbounded span
    % sorts above every measured one -- which is what "widest" means here.
    max_member(Span-(Agent-Point), Spans).

% An endpoint that admits no dose at all gives a span with no upper end: low on the axis
% it changes nothing, high on it no dose is safe, so any point assumption would pick the
% answer. That is the atom `unbounded`, not a float infinity -- SWI writes infinity as
% "1.0Inf", which is not a number any JSON reader will take.
span_of(Regimen, Phenotypes, Drug, Point, Lo, Hi, Span) :-
    (   ceiling_with(Regimen, Phenotypes, Drug, Point, Hi, Tight),
        ceiling_with(Regimen, Phenotypes, Drug, Point, Lo, Loose),
        Tight > 0.0
    ->  Span is Loose / Tight
    ;   Span = unbounded ).

ceiling_with(Regimen, Phenotypes, Drug, Point, Value, Dose) :-
    max_dose([override(Point, Value)|Regimen], Phenotypes, chronic, Drug, Dose, _).

%! roster(-Entries) is det.
%  entry(Drug, Status, Points, LabelMax, Note) for every drug, so the GUI builds its
%  first screen from the fact base rather than a second hardcoded list.
roster(Entries) :-
    findall(entry(Drug, Status, Points, Max, Note),
            ( drug(Drug, Status),
              findall(P, acts(Drug, P), Points),
              ( label_max(Drug, Max) -> true ; Max = none ),
              note(Drug, Note) ),
            Entries).

% An unbounded span sorts above every measured one, so it always exceeds the threshold.
span_exceeds_threshold(unbounded) :- !.
span_exceeds_threshold(Span) :- bracket_threshold(Threshold), Span > Threshold.

% What the GUI says alongside the number. Every present_only drug in the regimen is
% named with what its presence actually did: ticking cyproheptadine changes nothing, and
% a user who cannot see that would reasonably assume it did.
notes(Regimen, Verdict, Frontier, Notes) :-
    findall(note(D, N),
            ( member(present(D), Regimen), note(D, N), \+ explained_by(Verdict, D) ),
            Presence),
    findall(note(none, N), binding_note(Verdict, Frontier, N), Binding),
    append(Presence, Binding, Notes).

% A drug the verdict already explains in full gets no second line under the answer: the
% bracketing reason and the note said the same thing twice.
explained_by(cannot_assess(bracket(Drug, _, _)), Drug).
explained_by(cannot_assess(unknown_drug(Drug)), Drug).

% The flagged frontier point already carries the label warning; repeating it here printed
% the same sentence twice.
binding_note(feasible, _, Note) :-
    chain:binding_constraint(chronic, Which, _),
    limit_in_words(Which, Words),
    format(string(Note), "over a long course the limit comes from ~w", [Words]).
binding_note(feasible, _, "this assumes none of the other drugs you ticked are given").

% The reader cannot act on which inequality bound first, but they can act on knowing that
% a long course is limited by how much the body adapts rather than by immediate toxicity.
limit_in_words(adaptation, "how far the body can adapt, not from immediate toxicity").
limit_in_words(toxicity,   "immediate toxicity").

% --- the boundary with Python ---------------------------------------------------------
% Results cross as JSON. pyswip hands compound terms back as text, and reassembling them
% in Python would mean a Prolog reader in Python; JSON is deserialisation instead, so
% every number and every verdict is still decided here.

%! assess_json(+Regimen, +Phenotypes, +Signs, +Proposed, -Json) is det.
assess_json(Regimen, Phenotypes, Signs, Proposed, Json) :-
    assess(Regimen, Phenotypes, Signs, Proposed, Results),
    maplist(result_json, Results, Dicts),
    with_output_to(string(Json), json_write_dict(current_output, Dicts, [width(0)])).

result_json(result(Drug, Verdict, Frontier, Notes),
            _{drug: Drug, verdict: Name, reason: Reason,
              frontier: Points, notes: NoteDicts}) :-
    verdict_json(Verdict, Name, Reason),
    maplist([point(C, D, F), _{course: C, mg_per_day: D, flag: F}]>>true,
            Frontier, Points),
    maplist(note_json, Notes, NoteDicts).

% A note about the answer belongs to no drug; one about a drug carries it, so the view can
% spell the name and the reader can tell two identical notes apart.
note_json(note(none, Text), _{drug: null, text: Text}) :- !.
note_json(note(Drug, Text), _{drug: Drug, text: Text}).

verdict_json(cannot_assess(Reason), cannot_assess, Text) :-
    !, term_string(Reason, Text).
verdict_json(Verdict, Verdict, null).

%! roster_json(-Json) is det.
roster_json(Json) :-
    roster(Entries),
    maplist([entry(D, S, P, M, N),
             _{drug: D, status: S, points: P, label_max: M, note: N}]>>true,
            Entries, Dicts),
    with_output_to(string(Json), json_write_dict(current_output, Dicts, [width(0)])).
