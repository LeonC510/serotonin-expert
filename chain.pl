% The §1 chain, stages 4.1 and 4.2: dose -> plasma concentration -> target engagement.
% Everything here is posted into the CLP(R) store. A regimen is a list of
%   dose(Name, MgPerDay)   a dosable drug; MgPerDay may be a store variable
%   present(Name)          a present_only drug, at its stated occupancy
%   override(Point, Value) pins an axis, used for bracketing and the sweeps

:- module(chain, [ exposure/4, engagement/5, axis_values/6 ]).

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
