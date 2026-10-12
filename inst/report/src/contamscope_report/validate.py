"""Text views of a document with revisions accepted or rejected, the revision census, and the round checks."""
from collections import Counter

from .ooxml import W, owner_paragraph

REVISION_TAGS = (W + "ins", W + "del", W + "rPrChange")


def revisions(root):
    return list(root.iter(*REVISION_TAGS))


def _visible(node, p, reject):
    a = node.getparent()
    while a is not None and a is not p:
        if a.tag == W + "ins" and reject(a):
            return False
        if a.tag == W + "del" and not reject(a):
            return False
        a = a.getparent()
    return True


def _mark_kept(p, reject):
    rpr = p.find(f"{W}pPr/{W}rPr")
    if rpr is None:
        return True
    ins, dele = rpr.find(W + "ins"), rpr.find(W + "del")
    if ins is not None and reject(ins):
        return False
    if dele is not None and not reject(dele):
        return False
    return True


def view(root, reject):
    """Document text with each revision rejected when reject(rev) is true, accepted otherwise.
    A removed paragraph mark joins the paragraph to the next one, as Word does."""
    out, buf = [], ""
    for p in root.iter(W + "p"):
        for node in p.iter(W + "t", W + "delText"):
            if owner_paragraph(node) is p and _visible(node, p, reject):
                buf += node.text or ""
        if _mark_kept(p, reject):
            out.append(buf)
            buf = ""
    if buf:
        out.append(buf)
    return "\n".join(out)


def accept_all(root):
    return view(root, lambda rev: False)


def reject_all(root):
    return view(root, lambda rev: True)


def reject_ids(root, ids):
    return view(root, lambda rev: rev.get(W + "id") in ids)


def classify(before_root, after_root, author, date):
    """Split the revisions new in `after_root` into ours (author and date of this round), splits (an earlier
    insertion cut in two: same author and date as an earlier revision) and foreign (anything else)."""
    old_ids = {e.get(W + "id") for e in revisions(before_root)}
    old_keys = {(e.get(W + "author"), e.get(W + "date")) for e in revisions(before_root)}
    ours, splits, foreign = [], [], []
    for e in revisions(after_root):
        if e.get(W + "id") in old_ids:
            continue
        key = (e.get(W + "author"), e.get(W + "date"))
        if key == (author, date):
            ours.append(e)
        elif e.tag == W + "ins" and key in old_keys:
            splits.append(e)
        else:
            foreign.append(e)
    return ours, splits, foreign


def chars_by_revision_key(root):
    """Characters of text held inside insertions, per (author, date) of the innermost w:ins."""
    counts = Counter()
    for node in root.iter(W + "t", W + "delText"):
        a = node.getparent()
        while a is not None:
            if a.tag == W + "ins":
                counts[(a.get(W + "author"), a.get(W + "date"))] += len(node.text or "")
                break
            a = a.getparent()
    return counts
