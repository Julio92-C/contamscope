"""WordprocessingML names and small element helpers shared by every module."""
import copy

from lxml import etree

W = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
XML = "{http://www.w3.org/XML/1998/namespace}"
R = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
A = "{http://schemas.openxmlformats.org/drawingml/2006/main}"

# Child order of w:rPr (CT_RPr / CT_ParaRPr); the schema enforces it.
RPR_ORDER = [
    "ins", "del", "moveFrom", "moveTo", "rStyle", "rFonts", "b", "bCs", "i", "iCs", "caps", "smallCaps",
    "strike", "dstrike", "outline", "shadow", "emboss", "imprint", "noProof", "snapToGrid", "vanish",
    "webHidden", "color", "spacing", "w", "kern", "position", "sz", "szCs", "highlight", "u", "effect",
    "bdr", "shd", "fitText", "vertAlign", "rtl", "cs", "em", "lang", "eastAsianLayout", "specVanish",
    "oMath", "rPrChange",
]
_RANK = {W + t: i for i, t in enumerate(RPR_ORDER)}


def el(tag, **attrs):
    e = etree.Element(W + tag)
    for k, v in attrs.items():
        e.set(W + k, str(v))
    return e


def rpr_put(rpr, child):
    """Insert `child` into a w:rPr in schema order, replacing a child with the same tag."""
    for old in rpr.findall(child.tag):
        rpr.remove(old)
    rank = _RANK.get(child.tag, len(_RANK))
    for i, existing in enumerate(rpr):
        if _RANK.get(existing.tag, len(_RANK)) > rank:
            rpr.insert(i, child)
            return child
    rpr.append(child)
    return child


def rpr_set(rpr, tag, **attrs):
    return rpr_put(rpr, el(tag, **attrs))


def owner_paragraph(node):
    a = node.getparent()
    while a is not None and a.tag != W + "p":
        a = a.getparent()
    return a


def under(node, tag, stop):
    """True when an ancestor of `node` strictly below `stop` has `tag`."""
    a = node.getparent()
    while a is not None and a is not stop:
        if a.tag == tag:
            return True
        a = a.getparent()
    return False


def normalise_runs(p):
    """Split runs of paragraph p that hold several content children, so each text run has exactly one w:t."""
    for r in list(p.iter(W + "r")):
        if owner_paragraph(r) is not p or r.find(W + "t") is None:
            continue
        content = [c for c in r if c.tag != W + "rPr"]
        if len(content) < 2:
            continue
        rpr = r.find(W + "rPr")
        parent, idx = r.getparent(), r.getparent().index(r)
        parent.remove(r)
        for k, c in enumerate(content):
            nr = el("r")
            if rpr is not None:
                nr.append(copy.deepcopy(rpr))
            nr.append(c)
            parent.insert(idx + k, nr)


def live_runs(p):
    """Text runs of paragraph p in reading order: not deleted, not in a nested paragraph."""
    return [r for r in p.iter(W + "r")
            if owner_paragraph(r) is p and r.find(W + "t") is not None and not under(r, W + "del", p)]


def run_text(r):
    return "".join(t.text or "" for t in r.findall(W + "t"))


def live_text(p):
    return "".join(run_text(r) for r in live_runs(p))


def paragraphs(root):
    return list(root.iter(W + "p"))
