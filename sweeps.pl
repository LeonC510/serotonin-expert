% Sensitivity analyses and the efficiency measurement. Three of the report's claims rest
% on these, so they must be runnable; they are deliberately not in the GUI.
%
% The Kd sweep of §4.4 is dropped (decision 2): X = rho identically satisfies X =< X(4.8)
% iff rho =< 4.8 for every Kd, so the sweep it was meant to feed shows nothing.
%
% phi_sweep/2 is parameterised by file because the phi in {0, 0.5, 1} sensitivity needs
% one rho table per value and THIS REPO CARRIES ONLY phi = 1 (rho.csv). Generating the
% other two means re-running the §3 ODE model, which lives outside this program. The
% predicate runs the moment those tables exist.

:- module(sweeps, [ xmax_sweep/1, phi_sweep/2, timing/1, report/0 ]).

:- use_module(drugs).
:- use_module(rho).
:- use_module(solve).

% The §5.1 calibration bracket: the highest fold-change a reuptake blocker alone reaches
% at 95 % occupancy, and the fold-change for the MAOI 90 % + SSRI 90 % combination.
xmax_bracket(4.26, 5.40).

% The regimens the ceiling is reported for, named so the report can cite them.
sweep_regimen(drug_naive, []).
sweep_regimen(maoi_070,   [override(mao, 0.70)]).
sweep_regimen(maoi_099,   [override(mao, 0.99)]).
sweep_regimen(blocked,    [override(autoreceptor, 1.0)]).

%! xmax_sweep(-Rows) is det.
%  row(Regimen, Loose, Tight): the chronic sertraline ceiling at each end of the X_max
%  bracket. The span this produces for a drug-naive patient is §5.5's yardstick for
%  uncertainty the model already concedes.
xmax_sweep(Rows) :-
    xmax_bracket(Low, High),
    findall(row(Name, Loose, Tight),
            ( sweep_regimen(Name, Regimen),
              ceiling_at(Regimen, High, Loose),
              ceiling_at(Regimen, Low,  Tight) ),
            Rows).

% Measured at a course of 0 days, where the adaptation factor is 0 and §5.2 imposes no
% ceiling at all, so the bracket is measured on the constraint it belongs to. At any real
% course the adaptation ceiling is the tighter one and the bracket would not move at all,
% which is §5.2's own finding -- and is why the yardstick is quoted in toxicity-only terms.
ceiling_at(Regimen, XMax, Dose) :-
    solve:max_dose(Regimen, [], 0, sertraline, XMax, Dose, _).

%! phi_sweep(+Files, -Rows) is det.
%  row(File, Ceiling): the chronic drug-naive sertraline ceiling against each rho table.
%  phi = 1 is the structural repair of §3.3 that makes the SSRI/MAOI interaction arise at
%  all, so the report needs to show what the model says without it.
phi_sweep(Files, Rows) :-
    findall(row(File, Ceiling),
            ( member(File, Files),
              load_rho(File),
              solve:max_dose([], [], chronic, sertraline, Ceiling, _) ),
            Rows),
    load_rho('rho.csv').

%! timing(-Rows) is det.
%  row(RegimenSize, Milliseconds): solve time against the number of drugs in the regimen,
%  for the CS152 efficiency analysis. Measured on one full frontier, five bisections.
timing(Rows) :-
    solve:frontier([], [], sertraline, _),                 % warm up; discard
    timing_pool(Pool), length(Pool, Max),
    findall(row(N, Ms),
            ( between(0, Max, N),
              length(Regimen, N), append(Regimen, _, Pool),
              statistics(runtime, _),
              solve:frontier(Regimen, [], sertraline, _),
              statistics(runtime, [_, Ms]) ),
            Rows).

% Padding chosen so that adding a drug does not saturate an axis, so every full frontier
% is five real bisections and the curve measures regimen size rather than how fast an
% infeasible regimen fails. MAO drugs are unusable as padding: two irreversible inhibitors
% pool to theta = 0.995, and even phenelzine with St John's wort reaches 0.99001, both
% past the mao axis's top level of 0.99 — the regimen leaves the grid and returns in
% milliseconds, which would make the curve read backwards.
timing_pool([ present(cyproheptadine),    present(sumatriptan), present(buspirone),
              dose(citalopram, 1.0),      dose(fluoxetine, 1.0),
              dose(paroxetine, 1.0),      dose(venlafaxine_xr, 1.0) ]).

%! report is det.
report :-
    xmax_sweep(XRows),
    format("~nX_max bracket (chronic sertraline, toxicity constraint only)~n"),
    forall(member(row(N, Loose, Tight), XRows),
           ( Span is Loose/Tight,
             format("  ~w~t~14| rho=<5.40: ~1f   rho=<4.26: ~1f   span ~2fx~n",
                    [N, Loose, Tight, Span]) )),
    format("~nphi sweep~n"),
    phi_sweep(['rho.csv'], PRows),
    forall(member(row(F, C), PRows), format("  ~w~t~14| ~2f mg/day~n", [F, C])),
    format("  (phi = 0 and 0.5 need their own rho tables; this repo carries phi = 1 only)~n"),
    format("~nsolve time vs regimen size (one full frontier)~n"),
    timing(TRows),
    forall(member(row(N, Ms), TRows), format("  ~w drugs~t~14| ~w ms~n", [N, Ms])).
