# The two input screens and the results view. This file draws widgets and nothing else:
# every dose, verdict and threshold comes back from Prolog through expert.py.

import tkinter as tk
from tkinter import ttk

import gui_style as S
from expert import ExpertSystem

PHENOTYPES = ["cyp2d6", "cyp2c19", "cyp2b6"]
PHENOTYPE_VALUES = ["normal", "poor", "intermediate", "rapid", "ultrarapid"]
SIGNS = [
    ("spontaneous_clonus", "spontaneous clonus"),
    ("ocular_clonus", "ocular clonus"),
    ("inducible_clonus", "inducible clonus"),
    ("agitation", "agitation"),
    ("diaphoresis", "diaphoresis"),
    ("tremor", "tremor"),
    ("hyperreflexia", "hyperreflexia"),
    ("hypertonia", "hypertonia"),
    ("temperature_above_38", "temperature above 38 C"),
]
COURSE_LABELS = {7: "7 d", 14: "14 d", 28: "28 d", 90: "90 d", "chronic": "chronic"}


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
            errors.append(f"{drug}: dose must be a number, not {text!r}")
            continue
        if mg <= 0:
            errors.append(f"{drug}: dose must be greater than zero")
            continue
        regimen.append(("dose", drug, mg))
    return ([] if errors else regimen), errors


def format_result(result):
    """The lines for one result block. The verdict decides which lines exist."""
    verdict = result["verdict"]
    head = {
        "feasible": "feasible",
        "no_safe_dose": "no safe dose",
        "gated": "gated - stop serotonergic drugs",
        "cannot_assess": "cannot assess",
    }[verdict]
    lines = [f"{result['drug']}  -  {head}"]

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
            lines.append("    * beyond the label maximum; k_i is not valid there")
    elif verdict == "gated":
        lines.append("    Hunter criteria met; no dose was computed")
    elif verdict == "no_safe_dose":
        lines.append("    the existing regimen alone already breaks a ceiling,")
        lines.append("    so no positive dose is feasible")
    elif verdict == "cannot_assess":
        lines.append(f"    {_reason(result['reason'])}")

    lines.extend(f"    {note}" for note in result["notes"])
    return lines


def _reason(reason):
    """Render cannot_assess's reason. The 1.75x is named so the user can weigh it."""
    if reason is None:
        return "no reason given"
    if reason.startswith("bracket("):
        agent, point, span = (p.strip() for p in reason[len("bracket("):-1].split(","))
        if span == "unbounded":
            moves = ("one end of that interval leaves no safe dose at all, so any "
                     "assumption would pick the answer")
        else:
            moves = (f"bracketing it moves the ceiling {float(span):.2f}x, above the "
                     f"1.75x the model already concedes")
        return f"{agent} is unmeasured at the {point} axis; {moves}"
    if reason.startswith("unknown_drug("):
        drug = reason[len("unknown_drug("):-1]
        return f"{drug} is not representable by this model, so the answer is withheld"
    if reason.startswith("not_dosable("):
        drug = reason[len("not_dosable("):-1]
        return f"{drug} has no dose-to-exposure mapping, so it cannot take a dose"
    if reason == "beyond_validity":
        return "the regimen sits beyond the table's validity bound"
    return reason


class Window:
    def __init__(self, root):
        self.shell = S.Shell(root, "", "")
        self.expert = ExpertSystem()
        self.expert.load()
        self.roster = self.expert.roster()
        self.dosable = [d for d in self.roster if d["status"] == "dosable"]
        self.rows = {}
        self.phenotype_vars = {}
        self.sign_vars = {}
        self.proposed_vars = {}
        self.show_existing()

    # --- screen 1 --------------------------------------------------------------------
    def show_existing(self):
        self.shell.clear()
        self.shell.heading("Existing regimen",
                           "Leave a row blank if the patient is not taking it")
        inner = S.scrollable(self.shell.area)

        left = tk.Frame(inner, bg=S.CARD)
        left.grid(row=0, column=0, sticky="nw", padx=(18, 40), pady=16)
        S.label(left, "drug", font=(S.BODY, 12, "bold"), fg=S.MUTED).grid(row=0, column=0, sticky="w")
        S.label(left, "dose mg/day", font=(S.BODY, 12, "bold"), fg=S.MUTED).grid(row=0, column=1)
        S.label(left, "course days", font=(S.BODY, 12, "bold"), fg=S.MUTED).grid(row=0, column=2)

        for i, drug in enumerate(self.roster, start=1):
            S.label(left, drug["drug"]).grid(row=i, column=0, sticky="w", pady=1)
            if drug["status"] == "dosable":
                dose, course = S.entry(left), S.entry(left)
                dose.grid(row=i, column=1, padx=6, pady=1)
                course.grid(row=i, column=2, padx=6, pady=1)
                self.rows[drug["drug"]] = {"dose": dose, "course": course}
            else:
                var = tk.BooleanVar()
                ttk.Checkbutton(left, text="present", variable=var).grid(
                    row=i, column=1, columnspan=2, sticky="w", padx=6)
                self.rows[drug["drug"]] = {"present": var}
            S.label(left, drug["note"], font=(S.BODY, 11, "italic"), fg=S.MUTED,
                    wraplength=330).grid(row=i, column=3, sticky="w", padx=(14, 0))

        right = tk.Frame(inner, bg=S.CARD)
        right.grid(row=0, column=1, sticky="nw", pady=16)
        S.label(right, "Patient", font=(S.HAND, 17, "bold")).pack(anchor="w")
        for enzyme in PHENOTYPES:
            line = tk.Frame(right, bg=S.CARD)
            line.pack(anchor="w", pady=2)
            S.label(line, enzyme.upper(), width=9).pack(side="left")
            var = tk.StringVar(value="normal")
            ttk.Combobox(line, textvariable=var, values=PHENOTYPE_VALUES, width=13,
                         state="readonly").pack(side="left")
            self.phenotype_vars[enzyme] = var

        S.label(right, "Signs now", font=(S.HAND, 17, "bold")).pack(anchor="w", pady=(14, 0))
        for key, text in SIGNS:
            var = tk.BooleanVar()
            ttk.Checkbutton(right, text=text, variable=var).pack(anchor="w")
            self.sign_vars[key] = var

        ttk.Button(self.shell.footer, text="Next  >", style="Accent.TButton",
                   command=self.show_prescribe).pack(side="right")

    # --- screen 2 --------------------------------------------------------------------
    def show_prescribe(self):
        regimen, errors = self._read_form()
        if errors:
            self.shell.status.config(text="\n".join(errors))
            return
        self.regimen = regimen
        self.shell.clear()
        self.shell.heading("Drugs to prescribe",
                           "Only these five have a dose-to-exposure mapping")
        box = tk.Frame(self.shell.area, bg=S.CARD)
        box.pack(anchor="nw", padx=24, pady=20)
        for drug in self.dosable:
            var = tk.BooleanVar()
            ttk.Checkbutton(box, text=drug["drug"], variable=var).pack(anchor="w", pady=3)
            self.proposed_vars[drug["drug"]] = var
        ttk.Button(self.shell.footer, text="<  Back", style="Plain.TButton",
                   command=self.show_existing).pack(side="left", padx=(12, 0))
        ttk.Button(self.shell.footer, text="Calculate", style="Accent.TButton",
                   command=self.calculate).pack(side="right")

    def _read_form(self):
        rows = {}
        for drug, widgets in self.rows.items():
            if "present" in widgets:
                rows[drug] = {"present": widgets["present"].get()}
            else:
                rows[drug] = {"dose": widgets["dose"].get(),
                              "course": widgets["course"].get()}
        return parse_regimen(rows, self._read_phenotypes())

    def _read_phenotypes(self):
        return {e: v.get() for e, v in self.phenotype_vars.items() if v.get() != "normal"}

    # --- results ---------------------------------------------------------------------
    def calculate(self):
        proposed = [d for d, v in self.proposed_vars.items() if v.get()]
        signs = [k for k, v in self.sign_vars.items() if v.get()]
        results = self.expert.assess(self.regimen, self._read_phenotypes(), signs, proposed)
        self.show_results(results, bool(proposed))

    def show_results(self, results, anything_proposed):
        self.shell.clear()
        self.shell.heading("Maximum safe dose",
                           "Each ceiling is computed with the other proposed drugs at zero")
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
