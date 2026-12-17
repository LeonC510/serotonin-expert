% The rho table: cleft 5-HT as a fold-change from the patient's own untreated
% baseline, on a four-axis grid generated from the §3 ODE model. There is no
% closed form to hand a solver, which is why §4.3 tabulates instead.

:- module(rho, [ load_rho/1, rho_grid/6, axis/2, rho_at/6 ]).

:- use_module(library(csv)).
:- use_module(library(clpr)).
:- use_module(library(apply)).
:- use_module(library(pairs)).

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

% --- quadrilinear interpolation, in log rho -------------------------------------------
% §4.3: within a grid cell the interpolation is linear in each axis, so the weighted sum
% of the corners' log rho goes into the store as one linear constraint, with clause
% indexing selecting the cell. That is idiomatic CLP, not a workaround for it.

%! span(+Index, +V, -Lo, -Hi, -Frac) is semidet.
%  Locates V between two adjacent levels of axis Index, failing when V is off the grid.
%  On a level exactly, Lo == Hi and Frac = 0.0, so grid points need no special case.
span(Index, V, Lo, Hi, Frac) :-
    axis(Index, Levels),
    Levels = [Bottom|_], last(Levels, Top),
    V >= Bottom, V =< Top,
    locate(Levels, V, Lo, Hi),
    ( Lo == Hi -> Frac = 0.0 ; Frac is (V - Lo)/(Hi - Lo) ).

locate([X|_], V, X, X)      :- V =:= X, !.
locate([A,B|_], V, A, B)    :- V > A, V < B, !.
locate([_|T], V, Lo, Hi)    :- locate(T, V, Lo, Hi).

%! corners(+Spans, -Corners) is det.
%  The 2^4 combinations with their product weights. A collapsed span contributes one
%  branch, not two, so a point on a level does not appear twice.
corners(Spans, Corners) :-
    findall(W-Coords,
            ( maplist(branch, Spans, Pairs),
              pairs_keys_values(Pairs, Coords, Ws),
              foldl([X,A,B]>>(B is A*X), Ws, 1.0, W) ),
            Corners).

branch(span(Lo,Lo,_), Lo-1.0) :- !.
branch(span(Lo,_,F),  Lo-W)   :- W is 1.0 - F.
branch(span(_,Hi,F),  Hi-F).

%! rho_at(+Sert, +Mao, +Blockade, +Efflux, -Rho, -Beyond) is semidet.
%  Fails if any axis value is off the grid: theta saturates at 1 while the sert axis
%  stops at 0.99, so extrapolating would return a confident wrong dose (§4.3).
%  Beyond is 1 when any of the cell's 16 corners is flagged.
rho_at(Sert, Mao, Blockade, Efflux, Rho, Beyond) :-
    span(0, Sert, S0, S1, Fs), span(1, Mao, M0, M1, Fm),
    span(2, Blockade, B0, B1, Fb), span(3, Efflux, E0, E1, Fe),
    corners([span(S0,S1,Fs), span(M0,M1,Fm), span(B0,B1,Fb), span(E0,E1,Fe)], Corners),
    maplist(corner_term, Corners, Terms, Flags),
    foldl([T,A,A+T]>>true, Terms, 0.0, Expr),
    { LogRho =:= Expr },
    max_list(Flags, Beyond),
    % library(clpr) rejects exp/1 and log/1 as expressions: it holds products passive
    % until a factor is ground, but has no transcendentals at all. The corner values are
    % ground facts, so their logs are computed here and enter the store as coefficients;
    % the exponentiation back is Prolog arithmetic feeding one more constraint, which is
    % what the ceilings then read. Note this in the completeness analysis.
    RhoValue is exp(LogRho),
    { Rho =:= RhoValue }.

% all four axes are bound but indexing is on the first argument only, so the lookup
% would leave a choicepoint per corner -- 16 of them per trial dose, across 40
% bisection iterations and five courses.
corner_term(W-[S,M,B,E], W*LogR, Flag) :-
    once(rho_grid(S, M, B, E, R, Flag)),
    LogR is log(R).
