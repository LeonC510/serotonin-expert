# The pyswip bridge. Prolog does every calculation; this file only moves data across.
# Adapted from the cafe recommender's bridge, minus the ask_user foreign predicate --
# there is no question flow any more, so there are no callbacks into Python and no
# background thread. The solve is one bounded query that cannot block on user input.
#
# Results cross as JSON, because pyswip hands compound terms back as text and
# reassembling them here would mean writing a Prolog reader in Python. Nothing in this
# file computes a number, chooses a verdict, or applies a threshold.

import json
from pathlib import Path

from pyswip import Prolog

HERE = Path(__file__).parent


def _regimen(items):
    """[("dose", "sertraline", 50.0), ("present", "phenelzine")] -> a Prolog list."""
    terms = [
        f"dose({i[1]}, {float(i[2])})" if i[0] == "dose" else f"present({i[1]})"
        for i in items
    ]
    return "[" + ", ".join(terms) + "]"


def _plist(items):
    return "[" + ", ".join(str(i) for i in items) + "]"


class ExpertSystem:
    def load(self):
        self.prolog = Prolog()
        self.prolog.consult(str(HERE / "main.pl"))

    def roster(self):
        """Every drug in the fact base, so the GUI does not keep a second list."""
        return self._json("solve:roster_json(Json)")

    def assess(self, regimen, phenotypes, signs, proposed):
        """One result per proposed drug. Every number in it was computed by Prolog."""
        if not proposed:
            return []
        goal = "solve:assess_json({}, {}, {}, {}, Json)".format(
            _regimen(regimen),
            _plist(f"{enzyme}-{value}" for enzyme, value in phenotypes.items()),
            _plist(signs),
            _plist(proposed),
        )
        return self._json(goal)

    def _json(self, goal):
        [answer] = list(self.prolog.query(goal, maxresult=1))
        text = answer["Json"]
        if isinstance(text, bytes):
            text = text.decode("utf-8")
        return json.loads(text)
