% run with: swipl -g run_tests -t halt test_rho.pl

:- use_module(library(plunit)).
:- use_module(library(clpr)).
:- use_module(rho).

set_nth0(0, [_|T], V, [V|T]).
set_nth0(N, [H|T], V, [H|T2]) :- N > 0, N1 is N - 1, set_nth0(N1, T, V, T2).

step_up(Axis, Coords, Up) :-
    nth0(Axis, Coords, V),
    rho:axis(Axis, Levels), nth0(I, Levels, V), J is I + 1, nth0(J, Levels, W),
    set_nth0(Axis, Coords, W, Up).

% the lower corner of every adjacent pair where rho falls as the axis rises
non_monotone_step(step(S,M,B,E)) :-
    rho:rho_grid(S, M, B, E, R0, _),
    member(Axis, [0,1,2,3]),
    step_up(Axis, [S,M,B,E], [S2,M2,B2,E2]),
    rho:rho_grid(S2, M2, B2, E2, R1, _),
    R1 < R0.

:- begin_tests(rho_table).

test(row_count) :- aggregate_all(count, rho:rho_grid(_,_,_,_,_,_), 5760).

test(baseline_is_exactly_one) :-
    once(rho:rho_grid(0.0, 0.0, 0.0, 0.0, R, 0)), abs(R - 1.0) < 1.0e-9.

test(axis_levels) :-
    once(rho:axis(0, S)), length(S, 16), last(S, 0.99),
    rho:axis(1, M), length(M, 8),  last(M, 0.99),
    rho:axis(2, B), length(B, 5),  last(B, 1.0),
    rho:axis(3, E), length(E, 9),  last(E, 800.0).

% csv_read_file/3 returns 1 and 1.0 as distinct terms, so exact-match lookup
% fails silently unless every axis value is floated on load
test(axis_values_are_floats) :-
    forall(rho:rho_grid(S,M,B,E,R,_),
           ( float(S), float(M), float(B), float(E), float(R) )).

% §4.3: rho is monotone non-decreasing in all four axes, apart from one documented
% slice at the untreated baseline, which must be left alone rather than clamped
test(monotone_except_the_documented_slice) :-
    findall(Step, non_monotone_step(Step), Bad),
    length(Bad, 4),
    forall(member(step(S,M,_,E), Bad),
           ( abs(S) < 1.0e-9, abs(M) < 1.0e-9, abs(E) < 1.0e-9 )).

test(beyond_validity_onset) :-
    aggregate_all(count, rho:rho_grid(_,_,_,_,_,1), 1197),
    aggregate_all(min(M), rho:rho_grid(_,M,_,_,_,1), Min),
    abs(Min - 0.7) < 1.0e-9.

% a silently inverted axis returns a confident wrong dose rather than crashing,
% so the baseline is the one thing checked on load
test(bad_baseline_throws) :-
    catch(rho:load_rho('test_data/rho_broken.csv'), error(rho_baseline(_), _), true),
    rho:load_rho('rho.csv').

:- end_tests(rho_table).

:- begin_tests(rho_interpolation).

test(grid_points_return_their_own_value, forall(member(c(S,M,B,E,Expect),
        [ c(0.95, 0.0,  0.0, 0.0, 4.26413),
          c(0.80, 0.0,  0.0, 0.0, 2.36127),
          c(0.90, 0.90, 0.0, 0.0, 5.3979),
          c(0.80, 0.0,  1.0, 0.0, 4.41406),
          c(0.95, 0.90, 1.0, 0.0, 29.8304) ]))) :-
    rho:rho_at(S, M, B, E, R, _), abs(R - Expect) < 0.001.

test(baseline_grid_point) :- rho:rho_at(0.0,0.0,0.0,0.0,R,0), abs(R-1.0) < 1.0e-6.

% between two levels the result is between the two corner values, and monotone
test(interpolates_between_levels) :-
    rho:rho_at(0.80,  0.0, 0.0, 0.0, Lo,  _),
    rho:rho_at(0.85,  0.0, 0.0, 0.0, Hi,  _),
    rho:rho_at(0.825, 0.0, 0.0, 0.0, Mid, _),
    Lo < Mid, Mid < Hi.

test(interpolates_in_log_space) :-
    rho:rho_at(0.80,  0.0, 0.0, 0.0, Lo,  _),
    rho:rho_at(0.85,  0.0, 0.0, 0.0, Hi,  _),
    rho:rho_at(0.825, 0.0, 0.0, 0.0, Mid, _),
    abs(Mid - sqrt(Lo*Hi)) < 1.0e-6.   % midpoint of a log-linear fit is the geometric mean

% Review Focus 1: above the top level the lookup fails rather than extrapolating.
% theta saturates at 1 but the sert axis stops at 0.99, so this case is reachable.
test(above_top_level_fails) :-
    \+ rho:rho_at(0.995, 0.0, 0.0, 0.0, _, _),
    \+ rho:rho_at(0.0, 0.0, 0.0, 900.0, _, _).

test(negative_axis_fails) :- \+ rho:rho_at(-0.1, 0.0, 0.0, 0.0, _, _).

% a cell inherits the flag from any of its 16 corners, so the flag spreads one cell
% *below* the lowest flagged grid row on each axis. Locate a flagged row rather than
% hardcoding one: which rows carry the flag is a property of the table.
test(a_cell_is_flagged_if_any_corner_is) :-
    rho:rho_grid(S, M, B, E, _, 1),
    rho:axis(0, Ss), nth0(I, Ss, S), I > 0, J is I - 1, nth0(J, Ss, Below),
    Mid is (S + Below)/2,
    rho:rho_at(Mid, M, B, E, _, 1), !.

test(an_unflagged_cell_is_not_flagged) :-
    rho:rho_at(0.3, 0.3, 0.0, 0.0, _, 0).

test(rho_is_a_clpr_variable) :-
    rho:rho_at(0.80, 0.0, 0.0, 0.0, R, _), { R > 2.0, R < 2.5 }.

:- end_tests(rho_interpolation).
