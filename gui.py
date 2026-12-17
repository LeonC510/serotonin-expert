# The two input screens and the results view. This file draws widgets and nothing else:
# every dose, verdict and threshold comes back from Prolog through expert.py.

import re
import tkinter as tk
from tkinter import ttk

import gui_style as S
from expert import ExpertSystem

PHENOTYPES = ["cyp2d6", "cyp2c19", "cyp2b6"]
PHENOTYPE_VALUES = ["normal", "poor", "intermediate", "rapid", "ultrarapid"]
SIGNS = [
    ("spontaneous_clonus", "Spontaneous clonus"),
    ("ocular_clonus", "Ocular clonus"),
    ("inducible_clonus", "Inducible clonus"),
    ("agitation", "Agitation"),
    ("diaphoresis", "Diaphoresis"),
    ("tremor", "Tremor"),
    ("hyperreflexia", "Hyperreflexia"),
    ("hypertonia", "Hypertonia"),
    ("temperature_above_38", "Temperature above 38 \u00b0C"),
]
COURSE_LABELS = {7: "7 d", 14: "14 d", 28: "28 d", 90: "90 d", "chronic": "Chronic"}

# Prolog atoms have to be lower_snake_case; that is its syntax, not how a drug or an
# enzyme is written. Spelling them out is the view's job, so these tables live here, and
# only the names the general rules get wrong need an entry.
NAMES = {
    "venlafaxine_xr": "venlafaxine XR",
    "st_johns_wort": "St John's wort",
    "mdma": "MDMA",
}
# What each axis of the model is, said as an effect a prescriber can picture.
EFFECTS = {
    "sert": "blocks serotonin reuptake",
    "mao": "blocks MAO",
    "autoreceptor": "blocks serotonin autoreceptors",
    "releaser": "releases serotonin",
    "receptor_5ht2a": "blocks serotonin receptors",
}


def label(name):
    """A drug or enzyme as a clinician writes it, capitalised for a row or a heading."""
    if name in NAMES:
        spelled = NAMES[name]
    elif re.fullmatch(r"cyp\d\w*", name):     # an enzyme, not cyproheptadine
        spelled = name.upper()
    else:
        spelled = name.replace("_", " ")
    return capitalised(spelled)


def effect(point):
    """What the model measures at this point, as a verb phrase."""
    return EFFECTS.get(point, "acts on serotonin")


def capitalised(text):
    """First letter up, the rest untouched: MDMA, 74%% and St John's wort survive."""
    return text[:1].upper() + text[1:]


def parse_regimen(rows, phenotypes):
    """Form state -> (regimen, errors). Pure; no tkinter, no arithmetic on doses.

    A blank dose means the drug is not taken, whatever the course says. A dose with a
    blank course is still taken: §6 says the course of an existing drug only confirms
    steady state, so there is nothing to default. A present_only or unknown drug has no
    dose field at all, because the program must not accept a dose it cannot convert.

    phenotypes is accepted and deliberately unused: it comes off the same form but is
    not part of a regimen, and taking it here is how that stays visible at the call site.
    """
    regimen, errors = [], []
    for drug, row in rows.items():
        if "present" in row:
            if row["present"]:
                regimen.append(("present", drug))
            continue
        text = (row.get("dose") or "").strip()
        if not text:
            continue
        try:
            mg = float(text)
        except ValueError:
            errors.append(f"{label(drug)}: dose must be a number, not {text!r}")
            continue
        if mg <= 0:
            errors.append(f"{label(drug)}: dose must be greater than zero")
            continue
        regimen.append(("dose", drug, mg))
    return ([] if errors else regimen), errors


def format_result(result):
    """The lines for one result block. The verdict decides which lines exist."""
    verdict = result["verdict"]
    head = {
        "feasible": "Dose found",
        "no_safe_dose": "No safe dose",
        "gated": "Stop serotonergic drugs",
        "cannot_assess": "Cannot assess",
    }[verdict]
    lines = [f"{label(result['drug'])}  -  {head}"]

    if verdict == "feasible":
        flagged = False
        for point in result["frontier"]:
            mark = ""
            if point["flag"] == "beyond_label":
                mark, flagged = " *", True
            lines.append(
                f"    {COURSE_LABELS[point['course']]:<9}"
                f"{point['mg_per_day']:>9.1f} mg/day{mark}"
            )
        if flagged:
            # k_i meant nothing to a reader: the point is that the dose-to-blood-level
            # fit was made inside the labelled range, so above it the figure is a guess.
            lines.append("    * Above the label's maximum dose, where the model's "
                         "dose-to-blood-level fit no longer holds: treat the figure "
                         "as an extrapolation")
    elif verdict == "gated":
        lines.append("    The signs ticked meet the Hunter criteria for serotonin")
        lines.append("    toxicity, so no dose was worked out")
    elif verdict == "no_safe_dose":
        lines.append("    The drugs already taken pass a safety limit on their own,")
        lines.append("    so no dose of this one is safe - not even the smallest")
    elif verdict == "cannot_assess":
        lines.append(f"    {_reason(result['reason'])}")

    lines.extend(f"    {_note(note)}" for note in result["notes"])
    return lines


def _note(note):
    """A note about a drug is prefixed with it, so two drugs carrying the same note are
    told apart; one about the answer stands alone."""
    if note["drug"] is None:
        return capitalised(note["text"])
    return f"{label(note['drug'])}: {note['text']}"


def _reason(reason):
    """Why no dose was worked out, in terms of what the prescriber can do about it. The
    fold-change is named so the reader can judge how much is being left open."""
    if reason is None:
        return "no reason given"
    if reason.startswith("bracket("):
        agent, point, span = (p.strip() for p in reason[len("bracket("):-1].split(","))
        if span == "unbounded":
            moves = ("at the strong end of that range no dose at all would be safe, "
                     "so the answer would be whatever was assumed")
        else:
            moves = (f"assuming the weak or the strong end changes the maximum dose "
                     f"{float(span):.2f}-fold, more than the model's own margin of "
                     f"error, so no single figure can be defended")
        return f"{label(agent)} {effect(point)} by an amount no one has measured, and {moves}"
    if reason.startswith("unknown_drug("):
        drug = label(reason[len("unknown_drug("):-1])
        return (f"{drug} is listed as currently taken and this model holds no data for "
                f"it, so no dose can be worked out while it is there")
    if reason.startswith("not_dosable("):
        drug = label(reason[len("not_dosable("):-1])
        return f"The model cannot turn a dose of {drug} into a blood level"
    if reason == "beyond_validity":
        return ("The drugs already taken push the model past the range it was tested "
                "over, so any figure would be a guess")
    return reason


class Window:
    def __init__(self, root):
        self.root = root
        self.shell = S.Shell(root, "", "")
        self.expert = ExpertSystem()
        self.expert.load()
        self.roster = self.expert.roster()
        self.dosable = [d for d in self.roster if d["status"] == "dosable"]
        self.rows = {}
        self.phenotype_vars = {}
        self.sign_vars = {}
        self.proposed_vars = {}
        # Every screen destroys the last one's widgets, so the form's state cannot live in
        # them: it is held here and each screen is drawn from it. Reading another screen's
        # widgets is what made Back raise TclError on a destroyed entry.
        self.form = {d["drug"]: {"dose": "", "course": ""} if d["status"] == "dosable"
                     else {"present": False} for d in self.roster}
        self.phenotypes = {enzyme: "normal" for enzyme in PHENOTYPES}
        self.signs = {key: False for key, _ in SIGNS}
        self.proposed = {d["drug"]: False for d in self.dosable}
        self.regimen, self.results = [], []
        self.show_existing()

    # --- screen 1 --------------------------------------------------------------------
    def show_existing(self):
        self.shell.clear()
        self.shell.heading("Patient current status", "")
        inner = S.scrollable(self.shell.area)

        left = tk.Frame(inner, bg=S.CARD)
        left.grid(row=0, column=0, sticky="nw", padx=(18, 40), pady=16)
        S.label(left, "Currently present drugs", font=(S.HAND, 17, "bold")).grid(
            row=0, column=0, columnspan=3, sticky="w")
        S.label(left, "Leave a row blank if the patient is not taking it",
                font=(S.BODY, 12, "italic"), fg=S.MUTED).grid(
            row=1, column=0, columnspan=3, sticky="w", pady=(0, 6))
        for column, text in enumerate(("Drug", "Dose mg/day", "Course days")):
            S.label(left, text, font=(S.BODY, 12, "bold"), fg=S.MUTED).grid(
                row=2, column=column, sticky="w" if column == 0 else "")

        for i, drug in enumerate(self.roster, start=3):
            S.label(left, label(drug["drug"])).grid(row=i, column=0, sticky="w", pady=1)
            held = self.form[drug["drug"]]
            if drug["status"] == "dosable":
                dose, course = S.entry(left), S.entry(left)
                dose.insert(0, held["dose"])
                course.insert(0, held["course"])
                dose.grid(row=i, column=1, padx=6, pady=1)
                course.grid(row=i, column=2, padx=6, pady=1)
                self.rows[drug["drug"]] = {"dose": dose, "course": course}
            else:
                var = tk.BooleanVar(value=held["present"])
                ttk.Checkbutton(left, text="Present", variable=var).grid(
                    row=i, column=1, columnspan=2, sticky="w", padx=6)
                self.rows[drug["drug"]] = {"present": var}

        right = tk.Frame(inner, bg=S.CARD)
        right.grid(row=0, column=1, sticky="nw", pady=16)
        S.label(right, "Genetics", font=(S.HAND, 17, "bold")).pack(anchor="w")
        for enzyme in PHENOTYPES:
            line = tk.Frame(right, bg=S.CARD)
            line.pack(anchor="w", pady=2)
            S.label(line, label(enzyme), width=9).pack(side="left")
            var = tk.StringVar(value=capitalised(self.phenotypes[enzyme]))
            ttk.Combobox(line, textvariable=var, width=13, state="readonly",
                         values=[capitalised(v) for v in PHENOTYPE_VALUES]).pack(side="left")
            self.phenotype_vars[enzyme] = var

        S.label(right, "Clinical signs", font=(S.HAND, 17, "bold")).pack(
            anchor="w", pady=(14, 0))
        for key, text in SIGNS:
            var = tk.BooleanVar(value=self.signs[key])
            ttk.Checkbutton(right, text=text, variable=var).pack(anchor="w")
            self.sign_vars[key] = var

        ttk.Button(self.shell.footer, text="Next  >", style="Accent.TButton",
                   command=self.advance).pack(side="right")

    def advance(self):
        """Leave screen 1: capture it, validate it, and only then draw screen 2. An
        invalid dose leaves the widgets untouched, so the typing survives the refusal."""
        self._capture_existing()
        regimen, errors = parse_regimen(self.form, self._read_phenotypes())
        if errors:
            self.shell.status.config(text="\n".join(errors))
            return
        self.regimen = regimen
        self.show_prescribe()

    # --- screen 2 --------------------------------------------------------------------
    def show_prescribe(self):
        """Draws screen 2 and reads nothing: the Back button on the results screen calls
        this, by which time screen 1's widgets are long destroyed."""
        self.shell.clear()
        self.shell.heading("Drugs to prescribe", "")
        box = tk.Frame(self.shell.area, bg=S.CARD)
        box.pack(anchor="nw", padx=24, pady=20)
        for drug in self.dosable:
            var = tk.BooleanVar(value=self.proposed[drug["drug"]])
            ttk.Checkbutton(box, text=label(drug["drug"]), variable=var).pack(
                anchor="w", pady=3)
            self.proposed_vars[drug["drug"]] = var
        ttk.Button(self.shell.footer, text="<  Back", style="Plain.TButton",
                   command=self.back_to_existing).pack(side="left", padx=(12, 0))
        ttk.Button(self.shell.footer, text="Calculate", style="Accent.TButton",
                   command=self.calculate).pack(side="right")

    def back_to_existing(self):
        self._capture_proposed()
        self.show_existing()

    def _capture_existing(self):
        """Screen 1's widgets -> plain state, before anything destroys them."""
        for drug, widgets in self.rows.items():
            self.form[drug] = {field: w.get() for field, w in widgets.items()}
        self.phenotypes = {e: v.get().lower() for e, v in self.phenotype_vars.items()}
        self.signs = {k: v.get() for k, v in self.sign_vars.items()}

    def _capture_proposed(self):
        self.proposed = {d: v.get() for d, v in self.proposed_vars.items()}

    def _read_phenotypes(self):
        return {e: v for e, v in self.phenotypes.items() if v != "normal"}

    # --- results ---------------------------------------------------------------------
    def calculate(self):
        self._capture_proposed()
        proposed = [d for d, on in self.proposed.items() if on]
        signs = [k for k, on in self.signs.items() if on]
        self.results = self.expert.assess(
            self.regimen, self._read_phenotypes(), signs, proposed)
        self.show_results(self.results, bool(proposed))

    def show_results(self, results, anything_proposed):
        self.shell.clear()
        self.shell.heading("Maximum safe dose",
                           "The largest dose the model can call safe, by course length")
        inner = S.scrollable(self.shell.area)
        if not anything_proposed:
            S.label(inner, "Nothing was selected to prescribe, so there is nothing to "
                           "calculate.\nGo back and tick at least one drug.",
                    fg=S.MUTED).pack(anchor="w", padx=24, pady=24)
        for result in results:
            block = tk.Frame(inner, bg=S.CARD)
            block.pack(anchor="w", fill="x", padx=24, pady=(18, 0))
            for i, line in enumerate(format_result(result)):
                bold = i == 0
                S.label(block, line,
                        font=(S.HAND, 16, "bold") if bold else (S.BODY, 13),
                        fg=S.INK if bold else S.MUTED,
                        wraplength=0 if bold else 760).pack(anchor="w")
        ttk.Button(self.shell.footer, text="<  Back", style="Plain.TButton",
                   command=self.show_prescribe).pack(side="left", padx=(12, 0))


def run():
    root = tk.Tk()
    Window(root)
    root.mainloop()
