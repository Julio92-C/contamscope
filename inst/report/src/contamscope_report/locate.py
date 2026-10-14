"""Find the paragraph, text span, table cell or figure an edit refers to."""
import copy

from .ooxml import A, W, XML, live_runs, live_text, normalise_runs, paragraphs, run_text


class LocateError(Exception):
    pass


def short(s, n=60):
    s = s.replace("\n", " ")
    return s if len(s) <= n else s[: n - 1] + "…"


def _hits(root, snippet):
    return [p for p in paragraphs(root) if snippet in live_text(p)]


def _one(hits, snippet):
    if not hits:
        raise LocateError(f"no paragraph contains {snippet!r}")
    if len(hits) > 1:
        shown = "; ".join(repr(short(live_text(p))) for p in hits[:3])
        raise LocateError(f"{len(hits)} paragraphs contain {snippet!r}: {shown}")
    normalise_runs(hits[0])
    return hits[0]


def find_paragraph(root, snippet):
    return _one(_hits(root, snippet), snippet)


def find_caption(root, snippet):
    """Like find_paragraph, but when several match, the one paragraph starting with the snippet wins."""
    hits = _hits(root, snippet)
    starting = [p for p in hits if live_text(p).lstrip().startswith(snippet)]
    return _one(starting if len(hits) > 1 and len(starting) == 1 else hits, snippet)


def find_span(p, needle, nth=None):
    text = live_text(p)
    starts, i = [], text.find(needle)
    while needle and i != -1:
        starts.append(i)
        i = text.find(needle, i + 1)
    if not starts:
        raise LocateError(f"{needle!r} not found in paragraph {short(text)!r}")
    if nth is not None and nth < 0:
        raise LocateError(f"nth must be 0 or more, got {nth}")
    if nth is None:
        if len(starts) > 1:
            raise LocateError(f"{needle!r} occurs {len(starts)} times in paragraph {short(text)!r}; give nth")
        nth = 0
    if nth >= len(starts):
        raise LocateError(f"nth={nth + 1} but {needle!r} occurs {len(starts)} time(s)")
    return starts[nth], starts[nth] + len(needle)


def split_run(r, i):
    # callers normalise runs first (find_paragraph / find_cell call normalise_runs): a text run holds one w:t
    text = run_text(r)
    if not 0 < i < len(text):
        raise ValueError(f"cannot split a run of {len(text)} characters at {i}")
    left, right = copy.deepcopy(r), copy.deepcopy(r)
    for part, piece in ((left, text[:i]), (right, text[i:])):
        t = part.find(W + "t")
        t.text = piece
        t.set(XML + "space", "preserve")
    parent, idx = r.getparent(), r.getparent().index(r)
    parent.remove(r)
    parent.insert(idx, left)
    parent.insert(idx + 1, right)
    return left, right


def _cut(p, boundary):
    pos = 0
    for r in live_runs(p):
        n = len(run_text(r))
        if pos < boundary < pos + n:
            split_run(r, boundary - pos)
            return
        pos += n


def runs_in_span(p, s, e):
    _cut(p, s)
    _cut(p, e)
    out, pos = [], 0
    for r in live_runs(p):
        n = len(run_text(r))
        if n and s <= pos and pos + n <= e:
            out.append(r)
        pos += n
    return out


def run_ending_at(p, e):
    _cut(p, e)
    pos = 0
    for r in live_runs(p):
        n = len(run_text(r))
        pos += n
        if n and pos == e:
            return r
    raise LocateError(f"no text run ends at character {e}")


def _side(p, step, kind):
    """Walk away from caption p in one direction, skipping paragraphs with no live text.
    Returns (candidates, last node of the candidate or None). kind is "tbl" (first table reached) or
    "blip" (the contiguous run of text-less image paragraphs reached first). Text or any other element ends the walk."""
    cands, last, node = [], None, getattr(p, step)()
    while node is not None:
        if kind == "tbl" and node.tag == W + "tbl":
            return [node], node
        if node.tag != W + "p" or live_text(node).strip():
            break
        blips = list(node.iter(A + "blip")) if kind == "blip" else []
        if blips:
            cands, last = cands + blips, node
        elif cands:
            break
        node = getattr(node, step)()
    return cands, last


def _claimed(last, step, label):
    """True if, beyond `last` (away from our caption), the next paragraph with text starts with the caption label."""
    node = getattr(last, step)()
    while node is not None:
        if node.tag != W + "p":
            return False
        text = live_text(node).strip()
        if text:
            return text.startswith(label)
        node = getattr(node, step)()
    return False


def _candidates(p, kind, own=()):
    """Candidates next to caption p: its own images, plus one per side; a side claimed by another caption is dropped
    when both sides have a candidate."""
    words = live_text(p).split()
    label = words[0] if words else ""
    sides = []
    for step in ("getprevious", "getnext"):
        cands, last = _side(p, step, kind)
        if len(cands) > 1:
            raise LocateError(f"{len(cands)} images next to the caption {short(live_text(p))!r}; a caption must identify exactly one")
        if cands:
            sides.append((cands[0], step, last))
    if len(sides) == 2 and label:
        kept = [sd for sd in sides if not _claimed(sd[2], sd[1], label)]
        if kept:
            sides = kept
    return list(own) + [sd[0] for sd in sides]


def find_table(root, caption):
    p = find_caption(root, caption)
    tables = _candidates(p, "tbl")
    if not tables:
        raise LocateError(f"no table next to the caption {caption!r}")
    if len(tables) > 1:
        raise LocateError(f"tables are on both sides of the caption {caption!r}")
    return tables[0]


def cell_text(tc):
    return " ".join(live_text(p) for p in tc.iter(W + "p")).strip()


def find_cell(tbl, row, column):
    rows = tbl.findall(W + "tr")
    hits = [tr for tr in rows if any(row in cell_text(tc) for tc in tr.findall(W + "tc"))]
    if len(hits) != 1:
        raise LocateError(f"{len(hits)} rows contain {row!r}; need exactly 1")
    cells = hits[0].findall(W + "tc")
    if isinstance(column, int):
        idx = column - 1
    else:
        header = [cell_text(tc) for tc in rows[0].findall(W + "tc")]
        idx_list = [i for i, h in enumerate(header) if column in h]
        if len(idx_list) != 1:
            raise LocateError(f"{len(idx_list)} header cells contain {column!r}; need exactly 1")
        idx = idx_list[0]
    if not 0 <= idx < len(cells):
        raise LocateError(f"column {column!r} is outside the row ({len(cells)} cells)")
    for p in cells[idx].iter(W + "p"):
        normalise_runs(p)
    return cells[idx]


def find_figure(root, caption):
    p = find_caption(root, caption)
    blips = _candidates(p, "blip", p.iter(A + "blip"))
    if not blips:
        raise LocateError(f"no image next to the caption {caption!r}")
    if len(blips) > 1:
        raise LocateError(f"{len(blips)} images next to the caption {caption!r}; a caption must identify exactly one")
    return blips[0]
