% The fact base. Every number here is sourced; see design_spec.md for the citation
% behind each block, and the design doc's decisions 3 and 8 for the status assignments.

:- module(drugs, [ drug/2, acts/2, ed50/2, ec50/2, k_i/2,
                   label_max/2, label_range/3,
                   occupancy/3, bracket/4, provenance/3,
                   m_cyp_factor/4, m_cyp/3, note/2 ]).

:- discontiguous drug/2.
:- discontiguous acts/2.
:- discontiguous occupancy/3.
:- discontiguous bracket/4.
:- discontiguous provenance/3.
:- discontiguous label_max/2.
:- discontiguous label_range/3.
:- discontiguous ed50/2.
:- discontiguous ec50/2.
:- discontiguous k_i/2.

% drug(Name, dosable | present_only | unknown)       §5.5
% acts(Name, sert | mao | autoreceptor | releaser | receptor_5ht2a)

% --- dosable: potency AND a dose->exposure mapping (Meyer et al. 2004, §4.1) ----------
% ed50 mg/day, ec50 µg/L, k_i = ec50/ed50 in µg/L per mg/day. label_* from the US labels.

drug(citalopram,     dosable).  acts(citalopram,     sert).
drug(fluoxetine,     dosable).  acts(fluoxetine,     sert).
drug(sertraline,     dosable).  acts(sertraline,     sert).
drug(paroxetine,     dosable).  acts(paroxetine,     sert).
drug(venlafaxine_xr, dosable).  acts(venlafaxine_xr, sert).

ed50(citalopram,  3.4).   ec50(citalopram,  11.7).  k_i(citalopram,  3.441).
ed50(fluoxetine,  2.7).   ec50(fluoxetine,  14.8).  k_i(fluoxetine,  5.481).
ed50(sertraline,  9.1).   ec50(sertraline,   1.1).  k_i(sertraline,  0.121).
ed50(paroxetine,  5.0).   ec50(paroxetine,   2.7).  k_i(paroxetine,  0.540).
ed50(venlafaxine_xr, 5.8). ec50(venlafaxine_xr, 3.4). k_i(venlafaxine_xr, 0.586).

label_max(citalopram,      40.0).  label_range(citalopram,     20.0,  40.0).
label_max(fluoxetine,      80.0).  label_range(fluoxetine,     20.0,  60.0).
label_max(sertraline,     200.0).  label_range(sertraline,     50.0, 200.0).
label_max(paroxetine,      50.0).  label_range(paroxetine,     20.0,  50.0).
label_max(venlafaxine_xr, 225.0).  label_range(venlafaxine_xr, 75.0, 225.0).

% --- present_only, class 6 (MAO) -----------------------------------------------------
% Irreversible non-selective inhibitors accumulate blockade across doses, so occupancy
% comes from the mechanism, not a measurement: no human figure exists for any of them.

drug(phenelzine,      present_only).  acts(phenelzine,      mao).
drug(tranylcypromine, present_only).  acts(tranylcypromine, mao).
drug(isocarboxazid,   present_only).  acts(isocarboxazid,   mao).
drug(moclobemide,     present_only).  acts(moclobemide,     mao).
drug(st_johns_wort,   present_only).  acts(st_johns_wort,   mao).
drug(linezolid,       present_only).  acts(linezolid,       mao).
drug(methylene_blue,  present_only).  acts(methylene_blue,  mao).

occupancy(phenelzine,      mao, 0.99).  provenance(phenelzine,      mao, mechanism).
occupancy(tranylcypromine, mao, 0.99).  provenance(tranylcypromine, mao, mechanism).
occupancy(isocarboxazid,   mao, 0.99).  provenance(isocarboxazid,   mao, mechanism).
occupancy(moclobemide,     mao, 0.74).  provenance(moclobemide,     mao, sourced).
occupancy(st_johns_wort,   mao, 0.03).  provenance(st_johns_wort,   mao, sourced).

% §5.5 places these in class 6 rather than leaving them `unknown`, but does not
% parameterise them. A bracket is the honest encoding of "belongs here, value unread".
bracket(linezolid,      mao, 0.0, 0.99).  provenance(linezolid,      mao, assumed).
bracket(methylene_blue, mao, 0.0, 0.99).  provenance(methylene_blue, mao, assumed).

% --- present_only, class 7 (5-HT2A) and class 8 (autoreceptor) ------------------------
% Class 7 is assumed absent: §4.4 clamps the antagonist term to (0,1], so omitting it
% can only tighten a ceiling. Buspirone is a 5-HT1A *agonist* and §4.3 gives agonism no
% credit, which is blockade 0 — not an unknown position on the axis.

drug(cyproheptadine, present_only).  acts(cyproheptadine, receptor_5ht2a).
drug(sumatriptan,    present_only).  acts(sumatriptan,    receptor_5ht2a).
drug(buspirone,      present_only).  acts(buspirone,      autoreceptor).
                                     acts(buspirone,      receptor_5ht2a).
drug(pindolol,       present_only).  acts(pindolol,       autoreceptor).

occupancy(cyproheptadine, receptor_5ht2a, 0.0).
provenance(cyproheptadine, receptor_5ht2a, assumed).
occupancy(sumatriptan,    receptor_5ht2a, 0.0).
provenance(sumatriptan,    receptor_5ht2a, assumed).
occupancy(buspirone,      autoreceptor,   0.0).
provenance(buspirone,      autoreceptor,   mechanism).
occupancy(buspirone,      receptor_5ht2a, 0.0).
provenance(buspirone,      receptor_5ht2a, mechanism).

bracket(pindolol, autoreceptor, 0.0, 1.0).  provenance(pindolol, autoreceptor, assumed).

% --- present_only, class 5 (releasers) ------------------------------------------------
% The efflux axis runs 0-800 in units §4.3 never names, and the conversion needs the
% release EC50 still unread in Berger et al. 1992. Neither member can be placed.

drug(mdma,         present_only).  acts(mdma,         releaser).
drug(fenfluramine, present_only).  acts(fenfluramine, releaser).

bracket(mdma,         releaser, 0.0, 800.0).  provenance(mdma,         releaser, assumed).
bracket(fenfluramine, releaser, 0.0, 800.0).  provenance(fenfluramine, releaser, assumed).

% --- unknown: fail closed -------------------------------------------------------------
% Non-linear pharmacokinetics and no entry in §5.5's assumption table, so there is
% nothing to assume. Listing it lets a user say "there is something you cannot model".

drug(tramadol, unknown).

% --- metaboliser status (CPIC, Bousman et al. 2023; §4.1) ------------------------------
% Only these four drug/enzyme/phenotype cells carry a number in the 2023 guideline.
% Everything else resolves to 1.0: inventing a factor for "slower titration" would be
% exactly the false precision §4.1 forbids.

m_cyp_factor(citalopram, cyp2c19, poor, 2.0).
m_cyp_factor(sertraline, cyp2c19, poor, 2.0).
m_cyp_factor(sertraline, cyp2b6,  poor, 1.333).
m_cyp_factor(paroxetine, cyp2d6,  poor, 2.0).

% Sertraline is governed by two enzymes and CPIC's Table 5 combines those cells, but
% that table was not retrieved. The maximum is the stronger of the two published
% recommendations; multiplying them would invent a combined value.
m_cyp(Name, Phenotypes, Factor) :-
    findall(F, ( member(Enzyme-Phenotype, Phenotypes),
                 m_cyp_factor(Name, Enzyme, Phenotype, F) ), Fs),
    max_list([1.0|Fs], Factor).

% --- what a drug's presence actually does, for the GUI --------------------------------
% Labelling is not decoration: ticking cyproheptadine changes nothing, and a user who
% cannot see that would reasonably assume it did.

note(citalopram,     "dose and course; SERT occupancy from Meyer et al. 2004").
note(fluoxetine,     "dose and course; SERT occupancy from Meyer et al. 2004").
note(sertraline,     "dose and course; SERT occupancy from Meyer et al. 2004").
note(paroxetine,     "dose and course; SERT occupancy from Meyer et al. 2004").
note(venlafaxine_xr, "dose and course; SERT occupancy from Meyer et al. 2004").

note(phenelzine,      "MAO inhibition assumed near-complete from mechanism, not measured").
note(tranylcypromine, "MAO inhibition assumed near-complete from mechanism, not measured").
note(isocarboxazid,   "MAO inhibition assumed near-complete from mechanism, not measured").
note(moclobemide,     "74% MAO-A occupancy, sourced (Sacher et al. 2011)").
note(st_johns_wort,   "under 5% MAO occupancy, sourced; near-inert here").
note(linezolid,       "MAO inhibitor, unparameterised; bracketed 0 to 0.99").
note(methylene_blue,  "MAO inhibitor, unparameterised; bracketed 0 to 0.99").

note(cyproheptadine, "assumed absent; no effect modelled").
note(sumatriptan,    "assumed absent; no effect modelled").
note(buspirone,      "5-HT1A agonist; no effect modelled, agonism gets no credit").
note(pindolol,       "autoreceptor blockade bracketed 0 to 1").

note(mdma,         "releaser efflux bracketed 0 to 800").
note(fenfluramine, "releaser efflux bracketed 0 to 800").

note(tramadol, "not representable; forces cannot-assess").
