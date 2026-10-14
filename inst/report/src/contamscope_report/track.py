"""Tracked edit operations. Every revision made here carries the round's author and date."""
import copy
import re

from .locate import run_ending_at, runs_in_span
from .ooxml import W, XML, el, live_runs, rpr_put, rpr_set

COLOURS = {"red": "FF0000", "black": "000000", "blue": "0000FF", "green": "00B050"}
ESCAPED_ASTERISK = "\x00"  # Private placeholder for \*
TOKEN = re.compile(r"(\*\*[^*]+\*\*|\*[^*]+\*)")


class EditError(Exception):
    pass


def colour_hex(name):
    if name is None:
        return None
    value = COLOURS.get(str(name).lower(), str(name))
    if not re.fullmatch(r"[0-9A-Fa-f]{6}", value):
        raise EditError(f"unknown colour {name!r}; use {', '.join(COLOURS)} or RRGGBB")
    return value.upper()


def clean_rpr(rpr):
    """Copy of a run's properties without bold, italic or revision marks (None gives an empty w:rPr)."""
    out = copy.deepcopy(rpr) if rpr is not None else el("rPr")
    for tag in ("b", "bCs", "i", "iCs", "rPrChange", "ins", "del"):
        for x in out.findall(W + tag):
            out.remove(x)
    return out


class Tracker:
    def __init__(self, root, author, date):
        self.root, self.author, self.date = root, author, date
        ids = [int(v) for e in root.iter() for v in [e.get(W + "id")] if v is not None and v.isdigit()]
        self._next = max(ids, default=0) + 1

    def mark(self, tag, author=None, date=None):
        e = el(tag, id=self._next, author=author or self.author, date=date or self.date)
        self._next += 1
        return e

    def renumber_duplicates(self):
        """Give every revision whose id was already used earlier in the document a fresh id (author and date
        kept). Splitting a run copies its w:rPrChange, and with it the id."""
        seen = set()
        for e in self.root.iter(W + "ins", W + "del", W + "rPrChange"):
            i = e.get(W + "id")
            if i in seen:
                e.set(W + "id", str(self._next))
                self._next += 1
            else:
                seen.add(i)

    def runs_for(self, text, base_rpr=None, colour=None):
        """Runs for `text` with *italic* and **bold** markup, formatted like base_rpr.

        New runs take the base run's formatting except bold and italic, which come only from markup.
        """
        # Replace escaped asterisks with a placeholder to protect them from markup parsing
        text = text.replace(r"\*", ESCAPED_ASTERISK)
        out = []
        for tok in TOKEN.split(text):
            if not tok:
                continue
            rpr = clean_rpr(base_rpr)
            if tok.startswith("**"):
                rpr_set(rpr, "b")
                tok = tok[2:-2]
            elif tok.startswith("*"):
                rpr_set(rpr, "i")
                tok = tok[1:-1]
            if colour:
                rpr_set(rpr, "color", val=colour)
            # Restore escaped asterisks from placeholder
            tok = tok.replace(ESCAPED_ASTERISK, "*")
            r, t = el("r"), el("t")
            if len(rpr):
                r.append(rpr)
            t.text = tok
            t.set(XML + "space", "preserve")
            r.append(t)
            out.append(r)
        return out

    def wrap_del(self, r):
        parent, idx = r.getparent(), r.getparent().index(r)
        d = self.mark("del")
        for t in r.findall(W + "t"):
            t.tag = W + "delText"
        parent.remove(r)
        d.append(r)
        parent.insert(idx, d)
        return d

    def place_after(self, node, runs):
        """Insert a new w:ins holding `runs` right after `node`, outside any enclosing w:ins or w:del.
        An enclosing w:ins is split in two; the second part keeps its author and date."""
        if not runs:
            return None
        while node.getparent().tag in (W + "ins", W + "del"):
            parent = node.getparent()
            if parent.tag == W + "ins":
                tail = list(parent)[parent.index(node) + 1:]
                if tail:
                    rest = self.mark("ins", author=parent.get(W + "author"), date=parent.get(W + "date"))
                    rest.extend(tail)
                    parent.addnext(rest)
            node = parent
        ins = self.mark("ins")
        ins.extend(runs)
        node.addnext(ins)
        return ins

    def replace(self, p, s, e, new, colour=None):
        """Replace span with `new` text, supporting *italic* and **bold** markup.

        New runs take base formatting except bold and italic, which come from markup.
        """
        span = runs_in_span(p, s, e)
        if not span:
            raise EditError("nothing to replace")
        new_runs = self.runs_for(new, span[0].find(W + "rPr"), colour) if new else []
        for r in span:
            self.wrap_del(r)
        self.place_after(span[-1], new_runs)

    def insert(self, p, e, text, colour=None):
        if not text:
            raise EditError("nothing to insert")
        r = run_ending_at(p, e)
        self.place_after(r, self.runs_for(text, r.find(W + "rPr"), colour))

    def paragraph_after(self, anchor, like, text, colour=None):
        """New tracked paragraph after `anchor`, formatted like paragraph `like`."""
        p = el("p")
        src = like.find(W + "pPr")
        ppr = copy.deepcopy(src) if src is not None else el("pPr")
        for tag in ("rPr", "sectPr", "pPrChange"):
            for x in ppr.findall(W + tag):
                ppr.remove(x)
        mark_rpr = el("rPr")
        mark_rpr.append(self.mark("ins"))
        ppr.append(mark_rpr)
        p.append(ppr)
        runs = live_runs(like)
        ins = self.mark("ins")
        ins.extend(self.runs_for(text, runs[0].find(W + "rPr") if runs else None, colour))
        p.append(ins)
        anchor.addnext(p)
        return p

    def delete_paragraph(self, p):
        """Tracked deletion of every text run and of the paragraph mark."""
        for r in live_runs(p):
            self.wrap_del(r)
        ppr = p.find(W + "pPr")
        if ppr is None:
            ppr = el("pPr")
            p.insert(0, ppr)
        rpr = ppr.find(W + "rPr")
        if rpr is None:
            rpr = el("rPr")
            after = [x for x in (ppr.find(W + "sectPr"), ppr.find(W + "pPrChange")) if x is not None]
            if after:
                after[0].addprevious(rpr)
            else:
                ppr.append(rpr)
        rpr_put(rpr, self.mark("del"))

    def recolour(self, runs, colour):
        """Tracked format change: new colour, with the old run properties kept in w:rPrChange."""
        runs = list({id(r): r for r in runs}.values())   # a run passed twice is changed once, order kept
        for r in runs:
            if r.find(f"{W}rPr/{W}rPrChange") is not None:
                raise EditError("this text already has a tracked format change; accept or reject it first")
        for r in runs:
            rpr = r.find(W + "rPr")
            if rpr is None:
                rpr = el("rPr")
                r.insert(0, rpr)
            old = copy.deepcopy(rpr)
            rpr_set(rpr, "color", val=colour)
            change = self.mark("rPrChange")
            change.append(old)
            rpr_put(rpr, change)

    def cell(self, tc, text, colour=None):
        """Tracked insertion at the end of the last paragraph of table cell `tc`."""
        paragraphs = tc.findall(W + "p")
        if not paragraphs:
            raise EditError("table cell has no paragraph")
        p = paragraphs[-1]
        runs = live_runs(p)
        if runs:
            self.place_after(runs[-1], self.runs_for(text, runs[-1].find(W + "rPr"), colour))
        else:
            ins = self.mark("ins")
            ins.extend(self.runs_for(text, None, colour))
            p.append(ins)
