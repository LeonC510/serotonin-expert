# What the modelled drugs are prescribed for

## Points of action, and the drugs the model carries at each

| # | Point of action | Model handle | Drugs modelled | Dosable? |
|---|---|---|---|---|
| 1 | Precursor supply | `btrp` (serum tryptophan) | L-tryptophan, 5-HTP | supplements, not prescriptions |
| 2 | Synthesis | `Vmax_TPH` | *(para-chlorophenylalanine — research only)* | **empty class** |
| 3 | Vesicular storage | `Vmax_MAT` | reserpine, tetrabenazine | `present_only` |
| 4 | Reuptake — block | `f_SERT` | fluoxetine, sertraline, citalopram, paroxetine, venlafaxine XR, tramadol | the five SSRIs `dosable`; tramadol `present_only` |
| 5 | Reuptake — reverse | release term | fenfluramine, MDMA | fenfluramine `dosable`; MDMA `present_only` |
| 6 | Breakdown | `f_MAO` | phenelzine, tranylcypromine, isocarboxazid, moclobemide, linezolid, methylene blue | all `present_only` |
| 7 | Receptors | downstream of `rho` | sumatriptan, cyproheptadine, buspirone | `present_only` |
| 8 | Autoreceptors | `release(e)` | buspirone, pindolol | `present_only` |

Buspirone appears at both 7 and 8: it is a 5-HT1A partial agonist acting at somatodendritic
autoreceptors and postsynaptic receptors alike, which is why the fact base must let one drug
carry separate potencies in several classes.

## The indications

The drugs span four clinical specialties, and that is the whole reason the interaction problem
exists.

**Psychiatry supplies the largest group.** SSRIs and SNRIs are first-line pharmacotherapy across
the anxiety disorders — generalised anxiety, panic disorder with agoraphobia, social anxiety —
as well as for depressive episodes, with benzodiazepines explicitly not recommended for routine
use ([Bandelow 2017](https://doi.org/10.31887/DCNS.2017.19.2/bbandelow)) (not read in full). The
largest network meta-analysis in generalised anxiety disorder, covering 89 trials and 25,441
randomised patients, found duloxetine, pregabalin, venlafaxine and escitalopram more efficacious
than placebo with relatively good acceptability, with buspirone also efficacious but on samples
too small to be confident ([Slee 2019](https://doi.org/10.1016/S0140-6736%2818%2931793-8))
(not read in full; the Lancet published a correction to this paper at 10.1016/S0140-6736(19)30857-8,
which was not opened).

**MAO inhibitors sit at the treatment-resistant end of the same pathway**, which is what makes
them dangerous in this model rather than merely rare. The classic irreversible agents —
phenelzine, tranylcypromine, isocarboxazid — are prescribed specifically for treatment-resistant
depression ([Van den Eynde 2022](https://doi.org/10.1017/S1092852922000906)) (not read in full),
and their efficacy in depressive episodes has been assessed by network meta-analysis
([Giménez-Palomo 2024](https://doi.org/10.1111/acps.13728)) (not read in full) alongside the
wider treatment-resistant armamentarium ([Jha 2023](https://doi.org/10.1176/appi.ajp.20230025))
(not read in full). The clinical consequence matters for the model: a patient reaching an MAOI
has usually failed an SSRI first, so the two drugs meet in the same patient during a switch.
The most lethal combination in the literature is therefore not a random pairing — it is the
predictable result of a treatment-resistance pathway, and the washout interval is what stands
between them.

**Neurology supplies three more classes, two of them repurposed.** Triptans are acute migraine
therapy. Fenfluramine, withdrawn as an anorectic over valvulopathy, now treats seizures in
Dravet syndrome: at 0.7 mg/kg/day it produced a 62.3 % greater reduction in mean monthly
convulsive seizure frequency than placebo in a randomised trial of 119 patients
([Lagae 2019](https://doi.org/10.1016/S0140-6736%2819%2932500-0)) (not read in full), replicated
in a third phase 3 trial of 143 patients at 64.8 %
([Sullivan 2023](https://doi.org/10.1111/epi.17737)) (not read in full). Tetrabenazine was the
first drug approved by the FDA for chorea associated with Huntington's disease
([Poon 2010](https://doi.org/10.1345/aph.1M582)) (not read in full). Both are prescribed by
specialists to patients who may be on an antidepressant from someone else.

**Pain medicine and infectious disease supply the agents nobody is watching for.** Tramadol is
an analgesic whose serotonergic action is incidental to why it is given; in a prospective series
of 158 tramadol poisonings, eight patients were treated for serotonin syndrome
([Tashakori 2010](https://doi.org/10.3109/15563651003709427)) (not read in full). Linezolid is
an antibiotic that happens to be a reversible MAO inhibitor — a risk recognised early in case
reports ([Huang 2006](https://doi.org/10.1592/phco.26.12.1784)) (not read in full) and later
quantified in patients already taking antidepressants
([Bai 2022](https://doi.org/10.1001/jamanetworkopen.2022.47426)) (not read in full).

## Why they co-prescribe

The combinations are not rare events. Across an annualised mean of 903.6 million US office-based
physician visits in 2013–14, 17.7 million — 2.0 % of all visits — resulted in prescribing an
opioid together with a triptan or an SSRI/SNRI; tramadol alone accounted for 18.6 % of the
opioid–SSRI/SNRI co-prescriptions and 21.8 % of the opioid–triptan ones
([Molina 2018](https://doi.org/10.2147/DHPS.S151073)) (not read in full). Antidepressant
prescribing itself is both large and indication-heterogeneous, with class, drug and indication
varying across countries ([Tamblyn 2020](https://doi.org/10.1111/jgs.16404)) (not read in full).

The structural point for the report is that these prescriptions originate in different clinics.
A psychiatrist manages the antidepressant, a neurologist the triptan or the antiseizure agent, a
surgeon or GP the tramadol, an inpatient team the linezolid. No single prescriber necessarily
sees the whole serotonergic load, and the interaction is not visible from any one of the
individual decisions. That is precisely the gap a constraint-based model addresses: it reasons
over the regimen rather than over any one drug.
