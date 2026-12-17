% The §1 chain, stages 4.1 and 4.2: dose -> plasma concentration -> target engagement.
% Everything here is posted into the CLP(R) store. A regimen is a list of
%   dose(Name, MgPerDay)   a dosable drug; MgPerDay may be a store variable
%   present(Name)          a present_only drug, at its stated occupancy
%   override(Point, Value) pins an axis, used for bracketing and the sweeps

:- module(chain, [ exposure/4, engagement/5, axis_values/6,
                   antagonist_factor/3, toxicity_index/4,
                   course_factor/2, ceilings/3, ceilings/4,
                   binding_constraint/3 ]).

:- use_module(library(clpr)).
:- use_module(drugs).

%! exposure(+Drug, +Dose, +Phenotypes, -C) is det.
%  §4.1: steady-state plasma concentration, linear in Dose so it activates immediately.
%
%  §4.1 writes this as C = k*D/m_cyp while tabulating m_cyp = 2.0 for a poor
%  metaboliser. Those two cannot both stand: dividing would halve a poor metaboliser's
%  concentration and so double the dose the ceiling permits, when CPIC asks for 50 % of
%  maintenance and §7 case 7 expects a *lower* ceiling. Multiplying is right at both
%  ends -- reduced clearance doubles exposure at a given dose (k = F/(CL*tau), and a
%  halved CL doubles k), and the permitted dose halves.
exposure(Drug, Dose, Phenotypes, C) :-
    k_i(Drug, K),
    m_cyp(Drug, Phenotypes, M),
    { C =:= K * Dose * M }.

%! engagement(+Point, +Regimen, +Phenotypes, -Theta, -F) is det.
%  §4.2: pool every drug acting at Point by competitive occupancy.
%  Written as F*(1+E) =:= 1, which is linear in F once E is linear in the doses,
%  and more correct than multiplying individual occupancies.
%  Theta saturates at 1 as dose rises: Meyer's fitted 90/92 % asymptotes are PET
%  measurement artefacts and are not carried through (design doc decision 1).
engagement(Point, Regimen, Phenotypes, Theta, F) :-
    pooled(Point, Regimen, Phenotypes, E),
    { F * (1 + E) =:= 1, Theta =:= 1 - F }.

% The competitive sum at one point of action. A dosed drug contributes C/EC50; a
% present_only drug contributes the E that reproduces its stated occupancy, which is
% exact for one drug and pools identically for several.
pooled(Point, Regimen, Phenotypes, E) :-
    foldl(contribution(Point, Phenotypes), Regimen, 0.0, E).

contribution(Point, Phenotypes, dose(Drug, Dose), E0, E) :-
    !,
    (   acts(Drug, Point)
    ->  exposure(Drug, Dose, Phenotypes, C), ec50(Drug, Ec), { E =:= E0 + C/Ec }
    ;   E = E0 ).
contribution(Point, _, present(Drug), E0, E) :-
    !,
    (   occupancy(Drug, Point, O), O > 0.0
    ->  Ei is O/(1 - O), { E =:= E0 + Ei }
    ;   E = E0 ).
contribution(_, _, _, E, E).

% An override pins its axis outright rather than contributing to the pooled sum: full
% blockade is occupancy 1.0, whose competitive equivalent E = O/(1-O) is unbounded, and
% pindolol's bracket runs to exactly 1.0. Several overrides at one point take the
% highest, which is the conservative end.
pinned(Point, Regimen, Value) :-
    findall(V, member(override(Point, V), Regimen), Vs),
    Vs \== [],
    max_list(Vs, Value).

occupancy_axis(Point, Regimen, Phenotypes, Value) :-
    (   pinned(Point, Regimen, Pin)
    ->  { Value =:= Pin }
    ;   engagement(Point, Regimen, Phenotypes, Value, _) ).

%! axis_values(+Regimen, +Phenotypes, -Sert, -Mao, -Blockade, -Efflux) is det.
%  The four arguments rho_at/6 takes. The three occupancy axes share one rule; the
%  releaser axis is a position on a 0-800 scale rather than a fraction, so it is summed
%  directly instead of being pooled.
axis_values(Regimen, Phenotypes, Sert, Mao, Blockade, Efflux) :-
    occupancy_axis(sert,         Regimen, Phenotypes, Sert),
    occupancy_axis(mao,          Regimen, Phenotypes, Mao),
    occupancy_axis(autoreceptor, Regimen, Phenotypes, Blockade),
    (   pinned(releaser, Regimen, Pin)
    ->  { Efflux =:= Pin }
    ;   foldl(efflux_term, Regimen, 0.0, Raw), { Efflux =:= Raw } ).

efflux_term(present(Drug), E0, E) :- !,
    ( occupancy(Drug, releaser, V) -> E is E0 + V ; E = E0 ).
efflux_term(_, E, E).

% --- §4.4 toxicity index -------------------------------------------------------------

%! antagonist_factor(+Regimen, +Phenotypes, -Factor) is det.
%  §4.4's 5-HT2A antagonist term, clamped to (0, 1]. A 5-HT2A antagonist may lower X; it
%  may never raise the permitted dose of anything else. Reversing established toxicity is
%  a different claim from licensing a higher dose in advance, and an uncapped term would
%  recommend more SSRI because the patient is on an antipsychotic.
antagonist_factor(Regimen, Phenotypes, Factor) :-
    engagement(receptor_5ht2a, Regimen, Phenotypes, Occupancy, _),
    { Factor =:= min(1, 1 - Occupancy) }.

%! toxicity_index(+Rho, +Regimen, +Phenotypes, -X) is det.
%  §4.4 option 2, adopted per design doc decision 2: X = rho, with the receptor-acting
%  class entering here rather than through rho. The agonist term of §4.4's full form is
%  omitted because no drug in the roster is a 5-HT2A agonist.
toxicity_index(Rho, Regimen, Phenotypes, X) :-
    antagonist_factor(Regimen, Phenotypes, Factor),
    { X =:= Rho * Factor }.

% --- §4.5 adaptation, §5.1 and §5.2 ceilings -----------------------------------------

%! course_factor(+Course, -F) is det.
%  §4.5: 1 - exp(-T/tau_adapt), tau_adapt = 17.5 days, the midpoint of the 14-21 day
%  range anchored to the clinical onset delay of SSRIs. Chronic is the limit, 1.
course_factor(chronic, 1.0) :- !.
course_factor(Days, F) :- F is 1 - exp(-Days/17.5).

%! ceilings(+X, +Rho, +Course) is semidet.
%  §5.1 X =< X_max, and §5.2 (rho-1)*(1-exp(-T/tau)) =< rho_ref - 1. g cancels out of the
%  adaptation constraint because both sides carry one factor of it (§4.5).
%  For chronic courses §5.2 is the tighter of the two, in every regimen measured.
ceilings(X, Rho, Course) :- ceilings(X, Rho, Course, 4.8).

%! ceilings(+X, +Rho, +Course, +XMax) is semidet.
%  XMax is a parameter so the §5.1 calibration bracket (4.26 to 5.40) can be swept.
ceilings(X, Rho, Course, XMax) :-
    course_factor(Course, F),
    { X =< XMax },
    { (Rho - 1) * F =< 1.361 }.

%! binding_constraint(+Course, -Which, -RhoCeiling) is det.
%  Which of the two ceilings is the active one at this course, and where it sits in rho.
%  §5.2's point, and the program should not make the reader derive it: for chronic courses
%  the adaptation ceiling is tighter than the toxicity ceiling, so a report that presents
%  X_max = 4.8 as its centrepiece while every chronic answer comes from §5.2 has
%  misdescribed its own program. A course of 0 days has no adaptation ceiling at all.
binding_constraint(Course, Which, Ceiling) :-
    course_factor(Course, F),
    (   F > 0.0,
        Adaptation is 1 + 1.361 / F,
        Adaptation =< 4.8
    ->  Which = adaptation, Ceiling = Adaptation
    ;   Which = toxicity,   Ceiling = 4.8 ).
