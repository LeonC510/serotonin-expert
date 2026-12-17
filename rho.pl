% The rho table: cleft 5-HT as a fold-change from the patient's own untreated
% baseline, on a four-axis grid generated from the §3 ODE model. There is no
% closed form to hand a solver, which is why §4.3 tabulates instead.

:- module(rho, [ load_rho/1, rho_grid/6, axis/2 ]).

:- use_module(library(csv)).

:- dynamic rho_grid/6.

%! load_rho(+File) is det.
%  rho.csv -> rho_grid(Sert, Mao, Blockade, Efflux, Rho, Beyond).
load_rho(File) :-
    reset_grid,
    csv_read_file(File, [_Header|Rows], []),
    forall(member(row(S,M,B,E,R,Beyond), Rows),
           ( Sf is float(S), Mf is float(M), Bf is float(B),
             Ef is float(E), Rf is float(R),
             assertz(rho_grid(Sf, Mf, Bf, Ef, Rf, Beyond)) )),
    compile_predicates([rho_grid/6]),          % restores static first-argument indexing
    check_baseline.

% compile_predicates/1 leaves rho_grid/6 static, so retractall cannot clear it on a
% reload. Abolishing and re-declaring is what lets the phi sweep point at another table.
reset_grid :-
    abolish(rho_grid/6),
    dynamic(rho_grid/6).

% An inverted axis does not crash, it returns a confident wrong dose. Compare
% numerically: csv_read_file/3 reads 1 and 1.0 as distinct terms, so unifying
% against 1.0 would fail for a table that is perfectly correct.
check_baseline :-
    (   rho_grid(0.0, 0.0, 0.0, 0.0, Base, _),
        abs(Base - 1.0) < 1.0e-9
    ->  true
    ;   ( rho_grid(0.0, 0.0, 0.0, 0.0, Found, _) -> true ; Found = missing ),
        throw(error(rho_baseline(Found), _))
    ).

%! axis(?Index, -Levels) is nondet.
%  Levels of axis Index (0..3, CSV column order), ascending and deduplicated.
axis(Index, Levels) :-
    axis_index(Index),
    findall(V, ( rho_grid(S,M,B,E,_,_), nth0(Index, [S,M,B,E], V) ), Vs),
    sort(Vs, Levels).

axis_index(0).  axis_index(1).  axis_index(2).  axis_index(3).

:- initialization(load_rho('rho.csv')).
