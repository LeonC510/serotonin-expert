# Colours, fonts and the window shell. Adapted from the cafe recommender's styling,
# with its pictures and question-card layout dropped: this is a clinical tool and the
# screens are tables, not one question at a time.

import tkinter as tk
from tkinter import ttk

PAPER = "#f7ecdd"
CARD = "#fffaf3"
INK = "#3b2a1e"
MUTED = "#8a7461"
ACCENT = "#7a4a26"
BORDER = "#d9c6ad"
HOVER = "#f1e2cc"
ALARM = "#8f2d20"

HAND = "Times New Roman"
BODY = "Times New Roman"


def theme(root):
    style = ttk.Style(root)
    style.theme_use("clam")
    style.configure("Accent.TButton", font=(BODY, 13, "bold"), padding=(16, 7),
                    background=ACCENT, foreground=CARD, bordercolor=ACCENT,
                    lightcolor=ACCENT, darkcolor=ACCENT)
    style.map("Accent.TButton", background=[("active", "#5e381b")])
    style.configure("Plain.TButton", font=(BODY, 12), padding=(12, 5), background=PAPER,
                    foreground=ACCENT, bordercolor=BORDER, lightcolor=PAPER,
                    darkcolor=PAPER)
    style.map("Plain.TButton", background=[("active", HOVER)])
    style.configure("TCheckbutton", background=CARD, foreground=INK, font=(BODY, 13))
    style.map("TCheckbutton", background=[("active", HOVER)])
    style.configure("TCombobox", fieldbackground="white", background=CARD)
    style.configure("Vertical.TScrollbar", background=HOVER, troughcolor=CARD,
                    bordercolor=CARD, arrowcolor=MUTED)
    return style


class Shell:
    """The window frame every screen is drawn into."""

    def __init__(self, root, title, subtitle):
        root.title("Maximum safe serotonergic dose")
        root.geometry("1020x720")
        root.minsize(880, 620)
        root.configure(bg=PAPER)
        theme(root)

        header = tk.Frame(root, bg=PAPER)
        header.pack(fill="x", padx=28, pady=(16, 0))
        self.title = tk.Label(header, text=title, font=(HAND, 26, "bold"),
                              bg=PAPER, fg=INK)
        self.title.pack(anchor="w")
        self.subtitle = tk.Label(header, text=subtitle, font=(BODY, 13, "italic"),
                                 bg=PAPER, fg=MUTED)
        self.subtitle.pack(anchor="w")

        self.footer = tk.Frame(root, bg=PAPER)
        self.footer.pack(side="bottom", fill="x", padx=28, pady=(0, 16))
        self.status = tk.Label(self.footer, text="", font=(BODY, 12), bg=PAPER, fg=ALARM,
                               justify="left")
        self.status.pack(side="left")

        body = tk.Frame(root, bg=PAPER)
        body.pack(fill="both", expand=True, padx=28, pady=10)
        self.area = tk.Frame(body, bg=CARD, highlightthickness=2,
                             highlightbackground=BORDER)
        self.area.pack(fill="both", expand=True)

    def clear(self):
        for child in self.area.winfo_children():
            child.destroy()
        for child in self.footer.winfo_children():
            if child is not self.status:
                child.destroy()
        self.status.config(text="")

    def heading(self, title, subtitle):
        self.title.config(text=title)
        self.subtitle.config(text=subtitle)
        # An empty label still reserves a line, which reads as a gap under the title.
        if subtitle:
            self.subtitle.pack(anchor="w")
        else:
            self.subtitle.pack_forget()


def scrollable(parent):
    """A vertically scrolling frame; the roster does not fit on one screen."""
    canvas = tk.Canvas(parent, bg=CARD, highlightthickness=0)
    bar = ttk.Scrollbar(parent, orient="vertical", command=canvas.yview)
    inner = tk.Frame(canvas, bg=CARD)
    inner.bind("<Configure>",
               lambda e: canvas.configure(scrollregion=canvas.bbox("all")))
    canvas.create_window((0, 0), window=inner, anchor="nw")
    canvas.configure(yscrollcommand=bar.set)
    canvas.pack(side="left", fill="both", expand=True)
    bar.pack(side="right", fill="y")
    canvas.bind_all("<MouseWheel>",
                    lambda e: canvas.yview_scroll(-1 * (e.delta // 3), "units"))
    return inner


def entry(parent, width=8):
    return tk.Entry(parent, font=(BODY, 13), width=width, bg="white", fg=INK,
                    relief="flat", highlightthickness=1, highlightbackground=BORDER,
                    highlightcolor=ACCENT, insertbackground=INK, justify="right")


def label(parent, text, font=(BODY, 13), fg=INK, bg=CARD, **kw):
    return tk.Label(parent, text=text, font=font, bg=bg, fg=fg, anchor="w",
                    justify="left", **kw)
