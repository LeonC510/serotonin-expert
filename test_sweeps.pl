% run with: swipl -g run_tests -t halt test_sweeps.pl

:- use_module(library(plunit)).
:- use_module(sweeps).

:- begin_tests(sweeps).

% §5.5's yardstick: the X_max bracket moves the drug-naive ceiling 302.8 -> 172.5
test(xmax_bracket_span_is_1_75) :-
    sweeps:xmax_sweep(Rows),
    once(member(row(drug_naive, Loose, Tight), Rows)),
    Span is Loose/Tight, abs(Span - 1.75) < 0.1.

test(phi_sweep_runs_on_the_one_table_we_have) :-
    sweeps:phi_sweep(['rho.csv'], Rows), length(Rows, 1).

% every requested size must appear: a row silently dropped because its regimen could not
% be built, or could not be solved, is how this measurement goes quietly wrong
test(timing_covers_every_regimen_size) :-
    sweeps:timing(Rows),
    sweeps:timing_pool(Pool), length(Pool, Max), Expected is Max + 1,
    length(Rows, Expected),
    forall(member(row(K, Ms), Rows), ( integer(K), number(Ms) )),
    findall(K, member(row(K, _), Rows), Ks),
    numlist(0, Max, Ks).

:- end_tests(sweeps).
