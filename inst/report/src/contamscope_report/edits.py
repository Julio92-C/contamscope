"""Load a round's edits file and apply every edit to a copy of the document, all or nothing."""
import datetime
import hashlib
import pathlib
from dataclasses import dataclass

import yaml

from .docx_io import copy_docx, image_part
from .locate import (LocateError, find_cell, find_figure, find_paragraph, find_span, find_table, runs_in_span,
                     short)
from .ooxml import R, live_runs
from .track import EditError, Tracker, colour_hex

# kind: (required fields, optional fields)
SCHEMA = {
    "replace": ({"in", "old", "new"}, {"nth", "colour"}),
    "insert": ({"in", "after", "text"}, {"nth", "colour"}),
    "paragraph_after": ({"anchor", "text"}, {"like", "colour"}),
    "delete_paragraph": ({"in"}, set()),
    "recolour": ({"in", "colour"}, {"text", "nth"}),
    "cell": ({"table", "row", "column", "text"}, {"colour"}),
    "figure": ({"caption", "new"}, set()),
}
TEXT_FIELDS = {"in", "old", "new", "after", "anchor", "like", "caption", "table", "row", "text", "colour"}
DATE_FORMAT = "%Y-%m-%dT%H:%M:%SZ"


class EditsError(Exception):
    def __init__(self, problems):
        self.problems = list(problems)
        super().__init__("\n".join(self.problems))


@dataclass
class RoundSpec:
    author: str
    date: str
    edits: list
    base_dir: pathlib.Path


def _date(value, problems):
    if value is None:
        return datetime.datetime.now(datetime.timezone.utc).strftime(DATE_FORMAT)
    if isinstance(value, datetime.datetime):
        if value.tzinfo is not None:
            value = value.astimezone(datetime.timezone.utc).replace(tzinfo=None)
        return value.strftime(DATE_FORMAT)
    try:
        datetime.datetime.strptime(str(value), DATE_FORMAT)
    except ValueError:
        problems.append(f"date {value!r} must look like 2026-10-09T12:00:00Z")
    return str(value)


def _whole_from_1(v):
    return isinstance(v, int) and not isinstance(v, bool) and v >= 1


def load_edits(path):
    path = pathlib.Path(path)
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        raise EditsError([f"{path.name}: not valid YAML: {exc}"])
    if data is None:
        data = {}
    if not isinstance(data, dict):
        raise EditsError(["the edits file must be a mapping with author, date and edits"])
    problems = []
    author = str(data.get("author") or "").strip()
    if not author:
        problems.append("author is required (the name the tracked changes are made under)")
    elif "claude" in author.lower():
        problems.append(f"author {author!r} refused: tracked changes carry the user's name, never Claude")
    date = _date(data.get("date"), problems)
    items, edits = data.get("edits"), []
    if not isinstance(items, list) or not items:
        problems.append("edits must be a non-empty list")
        items = []
    for k, item in enumerate(items, 1):
        if not isinstance(item, dict) or len(item) != 1:
            problems.append(f"edit {k}: must be one mapping, e.g. '- replace: {{in: ..., old: ..., new: ...}}'")
            continue
        (kind, args), = item.items()
        if kind not in SCHEMA:
            problems.append(f"edit {k}: unknown edit {kind!r}; one of {', '.join(SCHEMA)}")
            continue
        if not isinstance(args, dict):
            problems.append(f"edit {k} ({kind}): fields must be a mapping")
            continue
        required, optional = SCHEMA[kind]
        known = required | optional
        missing = required - args.keys()
        unknown = {str(key) for key in args if key not in known}
        if missing:
            problems.append(f"edit {k} ({kind}): missing {', '.join(sorted(missing))}")
        if unknown:
            problems.append(f"edit {k} ({kind}): unknown field(s) {', '.join(sorted(unknown))}")
        for field in TEXT_FIELDS & args.keys():
            value = args[field]
            if isinstance(value, str):
                continue
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                args[field] = str(value)
            elif value is None and (kind, field) in {("replace", "new"), ("recolour", "text")}:
                continue
            else:
                problems.append(f"edit {k} ({kind}): {field} must be text (put quotes round it)")
        if "nth" in args and not _whole_from_1(args["nth"]):
            problems.append(f"edit {k} ({kind}): nth must be a whole number from 1")
        if kind == "recolour" and "nth" in args and not args.get("text"):
            problems.append(f"edit {k} (recolour): nth needs text")
        if "column" in args and not (_whole_from_1(args["column"]) or isinstance(args["column"], str)):
            problems.append(f"edit {k} ({kind}): column must be a number from 1 or header text")
        edits.append((kind, args))
    if problems:
        raise EditsError(problems)
    return RoundSpec(author, date, edits, path.parent)


def _nth(a):
    return a["nth"] - 1 if "nth" in a else None


def _replace(doc, tr, a, base):
    p = find_paragraph(doc.root, a["in"])
    tr.replace(p, *find_span(p, a["old"], _nth(a)), a.get("new") or "", colour_hex(a.get("colour")))
    return f"{short(a['old'], 40)!r} -> {short(a.get('new') or '', 40)!r} in {short(a['in'], 40)!r}"


def _insert(doc, tr, a, base):
    p = find_paragraph(doc.root, a["in"])
    tr.insert(p, find_span(p, a["after"], _nth(a))[1], a["text"], colour_hex(a.get("colour")))
    return f"{short(a['text'], 40)!r} after {short(a['after'], 40)!r}"


def _paragraph_after(doc, tr, a, base):
    anchor = find_paragraph(doc.root, a["anchor"])
    like = find_paragraph(doc.root, a["like"]) if a.get("like") else anchor
    tr.paragraph_after(anchor, like, a["text"], colour_hex(a.get("colour")))
    return f"new paragraph {short(a['text'], 40)!r} after {short(a['anchor'], 40)!r}"


def _delete_paragraph(doc, tr, a, base):
    tr.delete_paragraph(find_paragraph(doc.root, a["in"]))
    return f"paragraph {short(a['in'], 40)!r} deleted"


def _recolour(doc, tr, a, base):
    p = find_paragraph(doc.root, a["in"])
    runs = runs_in_span(p, *find_span(p, a["text"], _nth(a))) if a.get("text") else live_runs(p)
    tr.recolour(runs, colour_hex(a["colour"]))
    return f"{short(a.get('text') or a['in'], 40)!r} recoloured {a['colour']}"


def _cell(doc, tr, a, base):
    tc = find_cell(find_table(doc.root, a["table"]), a["row"], a["column"])
    tr.cell(tc, a["text"], colour_hex(a.get("colour")))
    return f"{short(a['text'], 40)!r} in {a['table']!r} row {short(a['row'], 30)!r} column {a['column']!r}"


def _figure(doc, tr, a, base):
    blip = find_figure(doc.root, a["caption"])
    part = image_part(doc, blip.get(R + "embed"))
    new = pathlib.Path(base, a["new"])
    norm = {".jpeg": ".jpg"}
    old_ext, new_ext = (norm.get(x.lower(), x.lower()) for x in (pathlib.PurePosixPath(part).suffix, new.suffix))
    if old_ext != new_ext:
        raise EditError(f"the new image must be {old_ext} like the one it replaces, not {new_ext}")
    data = new.read_bytes()
    before = hashlib.md5(doc.parts[part]).hexdigest()
    doc.parts[part] = data
    return f"{part} replaced by {new.name} (md5 {before} -> {hashlib.md5(data).hexdigest()})"


_APPLY = {"replace": _replace, "insert": _insert, "paragraph_after": _paragraph_after,
          "delete_paragraph": _delete_paragraph, "recolour": _recolour, "cell": _cell, "figure": _figure}


def apply_edits(doc, spec):
    """Apply every edit, in order, to a copy of `doc`. Any failure raises EditsError listing all of them."""
    work = copy_docx(doc)
    tracker = Tracker(work.root, spec.author, spec.date)
    problems, applied, untracked = [], [], []
    for k, (kind, args) in enumerate(spec.edits, 1):
        try:
            where = _APPLY[kind](work, tracker, args, spec.base_dir)
        except (LocateError, EditError, ValueError, OSError) as exc:
            problems.append(f"edit {k} ({kind}): {exc}")
            continue
        (untracked if kind == "figure" else applied).append(f"{k}. {kind}: {where}")
    if problems:
        raise EditsError(problems)
    tracker.renumber_duplicates()
    return work, applied, untracked
