% §5.3, the clinical gate: the Hunter Serotonin Toxicity Criteria (Dunkley et al. 2003),
% run before any arithmetic. If a clause fires the answer is "stop serotonergic drugs",
% not a dose. Pure logic programming, no arithmetic anywhere.
%
% §5.3 asked that the branch structure be verified at source before implementing, and
% that check found the specification's reconstruction WRONG. §5.3 pairs ocular clonus
% with agitation and inducible clonus with diaphoresis one-to-one; the criteria actually
% pair EITHER clonus with EITHER of agitation and diaphoresis, so the reconstruction
% silently failed to gate ocular clonus + diaphoresis and inducible clonus + agitation.
% Both meet the Hunter criteria. Verified against Ables & Nagubilli, Am Fam Physician
% 2010;81(9):1139-42 (PMID 20433130), which reproduces the rules verbatim, with the
% seven-feature set confirmed in Dunkley et al. 2003 (doi:10.1093/qjmed/hcg109).
%
% LIMITATION, for the report: the criteria were derived in overdose patients and are not
% validated in patients who develop toxicity on therapeutic doses.

:- module(hunter, [ sign/1, unsafe_now/1 ]).

sign(spontaneous_clonus).
sign(ocular_clonus).
sign(inducible_clonus).
sign(agitation).
sign(diaphoresis).
sign(tremor).
sign(hyperreflexia).
sign(hypertonia).
sign(temperature_above_38).

%! unsafe_now(+Signs) is semidet.
%  True when the patient's signs satisfy any Hunter criterion. Throws on a sign outside
%  the vocabulary rather than ignoring it: a misspelled sign that silently never gates is
%  the dangerous failure here, since gating is the whole purpose of this module.
unsafe_now(Signs) :-
    forall(member(S, Signs),
           ( sign(S) -> true ; throw(error(domain_error(serotonin_sign, S), _)) )),
    once(fires(Signs)).   % the gate is a yes-or-no, not an enumeration of which clause fired

fires(Signs) :- memberchk(spontaneous_clonus, Signs).
fires(Signs) :- ( memberchk(inducible_clonus, Signs) ; memberchk(ocular_clonus, Signs) ),
                ( memberchk(agitation, Signs)        ; memberchk(diaphoresis, Signs) ).
fires(Signs) :- memberchk(tremor, Signs),           memberchk(hyperreflexia, Signs).
fires(Signs) :- memberchk(hypertonia, Signs),       memberchk(temperature_above_38, Signs),
                ( memberchk(ocular_clonus, Signs) ; memberchk(inducible_clonus, Signs) ).
