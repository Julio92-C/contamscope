"""contamscope-draft: builds the first report docx from a draft source (spec 2026-10-14-report-draft-design.md)."""
import argparse
import csv
import json
import os
import re
import sys
from dataclasses import dataclass, field

import yaml

RED = "FF0000"
LANGUAGE = "en-GB"
FIGURE_WIDTH_CM = 16
ESCAPED_ASTERISK = "\x00"
TOKEN = re.compile(r"\{\{(.*?)\}\}")
MARKUP = re.compile(r"(\*\*[^*]+\*\*|\*[^*]+\*)")
FORMAT_SPEC = re.compile(r"^[<>=^]?[+\- ]?#?0?\d*[,_]?(\.\d+)?[bcdeEfFgGnosxX%]?$")
FIGURE_LINE = re.compile(r"^!\[(\d+)(?:\s+(.+?))?(?:\s+#(\d+))?\]$")
PART = re.compile(r"_p(\d+)\.png$")
TYPED_NUMBER = re.compile(r"(?<![\w.,])\d+(?:[.,]\d+)*(?![\w])")
NUMBERED_REF = re.compile(r"\b(?:Figures?|Tables?)\s+[A-Z]?\d+", re.I)
ITALIC_UNITS = {"genus", "species"}
RED_MARKER = "[red]"
RED_OPENING = "*Biological interpretation"


class DraftError(Exception):
    def __init__(self, problems):
        super().__init__("\n".join(problems))
        self.problems = problems


@dataclass
class Draft:
    title: str
    authors: list
    blocks: list                      # (kind, payload, heading_context)
    findings: dict
    figures: dict
    figures_dir: str
    errors: list = field(default_factory=list)
    warnings: list = field(default_factory=list)
    notes: dict = field(default_factory=dict)     # (where, kind) -> details, summarised into warnings
    used: dict = field(default_factory=dict)


# ---------- reading ----------

def _front_matter(text):
    m = re.match(r"^---\s*\n(.*?)\n---\s*\n", text, re.S)
    if not m:
        raise DraftError(["the source must start with a front-matter block between two '---' lines"])
    meta = yaml.safe_load(m.group(1)) or {}
    if not isinstance(meta, dict):
        raise DraftError(["the front matter must be a YAML mapping"])
    return meta, text[m.end():]


def _figures_index(path):
    out = {}
    with open(path, newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh):
            platform = row.get("platform") or ""
            platform = "" if platform == "NA" else platform
            part = PART.search(row.get("file") or "")
            out[(row["id"], platform, int(part.group(1)) if part else 1)] = row
    return out


def _figure_key(payload):
    fid, platform, part = payload
    return fid, platform or "", int(part or 1)


def _blocks(body):
    body = re.sub(r"<!--.*?-->", "", body, flags=re.S)
    # a heading or figure line is a block of its own even without blank lines around it
    body = re.sub(r"^(#{1,3}[ \t].*|!\[\d+[^\]]*\])[ \t]*$", r"\n\1\n", body, flags=re.M)
    blocks, heading = [], ""
    for chunk in re.split(r"\n\s*\n", body):
        lines = [ln.rstrip() for ln in chunk.strip("\n").split("\n") if ln.strip()]
        if not lines:
            continue
        first = lines[0].strip()
        m = re.match(r"^(#{1,3})\s+(.*)$", first)
        if m and len(lines) == 1:
            heading = m.group(2).strip()
            blocks.append(("heading", (len(m.group(1)), heading), heading))
        elif FIGURE_LINE.match(first) and len(lines) == 1:
            blocks.append(("figure", FIGURE_LINE.match(first).groups(), heading))
        elif first.startswith("Table:") or first.startswith("|"):
            caption = first[len("Table:"):].strip() if first.startswith("Table:") else ""
            rows = [ln.strip() for ln in (lines[1:] if first.startswith("Table:") else lines)]
            blocks.append(("table", (caption, rows), heading))
        elif all(ln.lstrip().startswith("- ") for ln in lines):
            blocks.append(("bullets", [ln.lstrip()[2:].strip() for ln in lines], heading))
        else:
            text = " ".join(ln.strip() for ln in lines)
            red = text.startswith(RED_MARKER) or text.startswith(RED_OPENING)
            if text.startswith(RED_MARKER):
                text = text[len(RED_MARKER):].strip()
            blocks.append(("paragraph", (text, red), heading))
    return blocks


def load(source_path):
    source_path = os.path.abspath(source_path)
    base = os.path.dirname(source_path)
    with open(source_path, encoding="utf-8-sig") as fh:
        meta, body = _front_matter(fh.read())
    problems = []
    for key in ("findings", "figures"):
        if not meta.get(key):
            problems.append(f"front matter: '{key}' is required")
        elif not os.path.isfile(os.path.join(base, meta[key])):
            problems.append(f"front matter: {key} file not found: {meta[key]}")
    if problems:
        raise DraftError(problems)
    with open(os.path.join(base, meta["findings"]), encoding="utf-8") as fh:
        findings = {f["id"]: f for f in json.load(fh)}
    figures_path = os.path.join(base, meta["figures"])
    authors = meta.get("authors") or []
    return Draft(title=str(meta.get("title") or "«…»"), authors=[authors] if isinstance(authors, str) else list(authors),
                 blocks=_blocks(body), findings=findings, figures=_figures_index(figures_path),
                 figures_dir=os.path.dirname(figures_path))


# ---------- values ----------

def _format(value, spec):
    if isinstance(value, bool):
        return "yes" if value else "no"
    if spec:
        return format(value, spec)
    if isinstance(value, int):
        return f"{value:,}"
    if isinstance(value, float):
        if abs(value) >= 1000:
            return f"{int(value):,}" if value.is_integer() else f"{value:,.1f}"
        return f"{value:.1f}"
    return str(value)


def _resolve(draft, inner, where):
    """One {{...}} token -> (text, italic) or None after recording an error."""
    fid, spec = inner.strip(), ""
    if ":" in fid:
        head, tail = fid.rsplit(":", 1)
        if FORMAT_SPEC.match(tail.strip()) and tail.strip():
            fid, spec = head.strip(), tail.strip()
    f = draft.findings.get(fid)
    if f is None:
        head = fid.rsplit(":", 1)[0].strip() if ":" in fid else None
        if head in draft.findings:
            draft.errors.append(f"{where}: bad format spec '{fid.rsplit(':', 1)[1]}' for '{head}'")
        else:
            draft.errors.append(f"{where}: unknown finding '{fid}'")
        return None
    if f.get("verified") is False:
        draft.errors.append(f"{where}: finding '{fid}' failed the independent check")
        return None
    value = f.get("value")
    if value is None or value == {}:
        draft.errors.append(f"{where}: finding '{fid}' has no value (NA)")
        return None
    try:
        text = _format(value, spec)
    except (ValueError, TypeError):
        draft.errors.append(f"{where}: format '{spec}' does not apply to the value of '{fid}' ({value!r})")
        return None
    setting = f.get("source") == "config"
    # contamscope before 0.2.4 wrote {} for findings of a run whose verification did not run
    verified = None if f.get("verified") == {} else f.get("verified")
    if verified is None and not setting and fid not in draft.used:
        draft.notes.setdefault((where, "unchecked"), []).append(fid)
    draft.used[fid] = (text, "setting" if setting else verified)
    return text, isinstance(value, str) and f.get("unit") in ITALIC_UNITS


def inline(draft, text, where):
    """Markup and tokens -> runs [(text, italic, bold)]."""
    runs = []
    text = text.replace("\\*", ESCAPED_ASTERISK)
    for piece in MARKUP.split(text):
        if not piece:
            continue
        bold = piece.startswith("**") and piece.endswith("**") and len(piece) > 4
        italic = not bold and piece.startswith("*") and piece.endswith("*") and len(piece) > 2
        inner = piece[2:-2] if bold else piece[1:-1] if italic else piece
        pos = 0
        for m in TOKEN.finditer(inner):
            if m.start() > pos:
                runs.append((inner[pos:m.start()], italic, bold))
            got = _resolve(draft, m.group(1), where)
            if got:
                runs.append((got[0], italic or got[1], bold))
            pos = m.end()
        if pos < len(inner):
            runs.append((inner[pos:], italic, bold))
    rest = TOKEN.sub("", text)
    if "{{" in rest or "}}" in rest:
        draft.errors.append(f"{where}: unbalanced '{{{{' or '}}}}'")
    return [(t.replace(ESCAPED_ASTERISK, "*"), i, b) for t, i, b in runs]


def _prose_checks(draft, text, where):
    bare = NUMBERED_REF.sub("", TOKEN.sub("", text))
    typed = TYPED_NUMBER.findall(bare)
    if typed:
        draft.notes.setdefault((where, "typed"), []).extend(typed)
    n = text.count("«")
    if n:
        draft.notes.setdefault((where, "placeholder"), []).extend(["«…»"] * n)


def _table_rows(rows):
    # split on | outside {{...}} tokens (finding ids contain |)
    cells = [[c.strip() for c in re.split(r"\|(?![^{]*\}\})", r.strip()[1:-1] if r.strip().endswith("|") else r.strip()[1:])]
             for r in rows if r.startswith("|")]
    return [r for r in cells if not all(re.fullmatch(r":?-{3,}:?", c) for c in r)]


def check(draft):
    """Resolves every token and runs the checks; fills draft.errors / draft.warnings."""
    for where, text in [("title", draft.title)] + [("authors", str(a)) for a in draft.authors]:
        inline(draft, text, where)
        _prose_checks(draft, text, where)
    for k, (kind, payload, heading) in enumerate(draft.blocks):
        where = f"under '{heading}'" if heading else "before the first heading"
        if kind == "heading":
            inline(draft, payload[1], f"heading '{payload[1]}'")
            nxt = draft.blocks[k + 1][0] if k + 1 < len(draft.blocks) else None
            if nxt != "paragraph":
                draft.warnings.append(f"heading '{payload[1]}': no description paragraph directly under it")
        elif kind == "paragraph":
            inline(draft, payload[0], where)
            _prose_checks(draft, payload[0], where)
        elif kind == "bullets":
            for b in payload:
                inline(draft, b, where)
                _prose_checks(draft, b, where)
        elif kind == "table":
            caption, rows = payload
            cells = _table_rows(rows)
            for r in rows:
                if not r.startswith("|"):
                    draft.errors.append(f"{where}: table line does not start with '|': {r[:40]!r}")
            if len(cells) < 1 or len({len(r) for r in cells}) != 1:
                draft.errors.append(f"{where}: the table needs a header row and rows with the same number of cells")
            for c in [caption] + [c for r in cells for c in r]:
                inline(draft, c, where)
                _prose_checks(draft, c, where)
        elif kind == "figure":
            fid, platform, part = payload
            row = draft.figures.get(_figure_key(payload))
            label = f"figure {fid}{' ' + platform if platform else ''}{' #' + part if part else ''}"
            if row is None:
                draft.errors.append(f"{where}: {label} is not in the figures index")
            elif row.get("status") != "written":
                draft.errors.append(f"{where}: {label} was not written ({row.get('reason') or row.get('status')})")
            elif not os.path.isfile(os.path.join(draft.figures_dir, row["file"])):
                draft.errors.append(f"{where}: {label}: image not found: {row['file']}")
    _summarise(draft)
    return draft


def _plural(n, word):
    return f"{n} {word}{'' if n == 1 else 's'}"


def _summarise(draft):
    """One warning per section and kind."""
    for (where, kind), items in draft.notes.items():
        if kind == "unchecked":
            draft.warnings.append(f"{where}: {_plural(len(items), 'finding')} not covered by the independent check "
                                  f"({', '.join(items[:3])}{', ...' if len(items) > 3 else ''})")
        elif kind == "typed":
            draft.warnings.append(f"{where}: number typed by hand ({', '.join(dict.fromkeys(items))}); "
                                  "use a {{finding}} token")
        else:
            draft.warnings.append(f"{where}: {_plural(len(items), 'placeholder')} «…» left")
    draft.notes = {}


# ---------- writing ----------

def _language(document):
    from docx.oxml.ns import qn
    from docx.oxml import OxmlElement
    defaults = document.styles.element.find(qn("w:docDefaults"))
    rpr = defaults.find(qn("w:rPrDefault")).find(qn("w:rPr"))
    lang = rpr.find(qn("w:lang"))
    if lang is None:
        lang = OxmlElement("w:lang")
        rpr.append(lang)
    lang.set(qn("w:val"), LANGUAGE)


def _runs(paragraph, runs, red=False):
    from docx.shared import RGBColor
    for text, italic, bold in runs:
        r = paragraph.add_run(text)
        r.italic = italic or None
        r.bold = bold or None
        if red:
            r.font.color.rgb = RGBColor.from_string(RED)


def write(draft, out_path):
    import docx
    from docx.enum.text import WD_ALIGN_PARAGRAPH
    from docx.shared import Cm, Pt

    d = docx.Document()
    normal = d.styles["Normal"]
    normal.font.name = "Calibri"
    normal.font.size = Pt(11)
    _language(d)
    quiet = Draft(draft.title, draft.authors, [], draft.findings, draft.figures, draft.figures_dir)
    t = d.add_heading("", level=0)
    _runs(t, inline(quiet, draft.title, "title"))
    if draft.authors:
        _runs(d.add_paragraph(), inline(quiet, ", ".join(str(a) for a in draft.authors), ""))
    nfig = ntab = 0
    for kind, payload, _ in draft.blocks:
        if kind == "heading":
            _runs(d.add_heading("", level=payload[0]), inline(quiet, payload[1], ""))
        elif kind == "paragraph":
            _runs(d.add_paragraph(), inline(quiet, payload[0], ""), red=payload[1])
        elif kind == "bullets":
            for b in payload:
                _runs(d.add_paragraph(style="List Bullet"), inline(quiet, b, ""))
        elif kind == "figure":
            nfig += 1
            row = draft.figures[_figure_key(payload)]
            d.add_picture(os.path.join(draft.figures_dir, row["file"]), width=Cm(FIGURE_WIDTH_CM))
            d.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap = d.add_paragraph(style="Caption")
            cap.add_run(f"Figure {nfig}. ").bold = True
            text = row["title"].rstrip(".") + "."
            if row.get("caption") and row["caption"] != "NA":
                text += " " + row["caption"]
            cap.add_run(text)
        elif kind == "table":
            caption, rows = payload
            cells = _table_rows(rows)
            ntab += 1
            cap = d.add_paragraph(style="Caption")
            cap.add_run(f"Table {ntab}. ").bold = True
            _runs(cap, inline(quiet, caption, ""))
            tbl = d.add_table(rows=len(cells), cols=len(cells[0]))
            tbl.style = "Table Grid"
            for i, r in enumerate(cells):
                for j, c in enumerate(r):
                    p = tbl.cell(i, j).paragraphs[0]
                    _runs(p, [(x, it, b or i == 0) for x, it, b in inline(quiet, c, "")])
    d.save(out_path)


def write_log(draft, out_path, log_path):
    lines = [f"# Draft log: {os.path.basename(out_path)}", "",
             f"{len(draft.used)} findings used; {sum(v is True for _, v in draft.used.values())} independently "
             f"checked, {sum(v is None for _, v in draft.used.values())} not covered by the check, "
             f"{sum(v == 'setting' for _, v in draft.used.values())} run settings.", "",
             "## Warnings", ""]
    lines += [f"- {w}" for w in draft.warnings] or ["None."]
    lines += ["", "## Findings used", "", "| Finding | Value | Checked |", "|---|---|---|"]
    lines += [f"| {k.replace('|', chr(92) + '|')} | {v} | {c if c == 'setting' else 'yes' if c else 'not covered' if c is None else 'no'} |"
              for k, (v, c) in draft.used.items()]
    with open(log_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")


def build(source_path, out=None, check_only=False):
    draft = check(load(source_path))
    if draft.errors:
        raise DraftError(draft.errors)
    out = os.path.abspath(out or os.path.join(os.path.dirname(os.path.abspath(source_path)), "report_round1.docx"))
    log = os.path.splitext(out)[0] + "_draft_log.md"
    if check_only:
        if os.path.exists(out):
            draft.warnings.append(f"{out} exists; a build would need --out")
        return draft, None
    for path in (out, log):
        if os.path.exists(path):
            raise DraftError([f"{path} exists; a draft is never written over an existing report (choose --out)"])
    if not os.path.isdir(os.path.dirname(out)):
        raise DraftError([f"output directory not found: {os.path.dirname(out)}"])
    write(draft, out)
    write_log(draft, out, log)
    return draft, out


def main(argv=None):
    ap = argparse.ArgumentParser(prog="contamscope-draft", description="Build the first report docx from a draft source.")
    ap.add_argument("source")
    ap.add_argument("--out", help="output .docx (default report_round1.docx next to the source)")
    ap.add_argument("--check", action="store_true", help="report errors and warnings; write nothing")
    a = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    try:
        draft, out = build(a.source, a.out, a.check)
    except DraftError as e:
        print("Nothing written:", file=sys.stderr)
        for p in e.problems:
            print(f"  - {p}", file=sys.stderr)
        return 2
    except (OSError, yaml.YAMLError, json.JSONDecodeError, KeyError) as e:
        print(f"Nothing written: {e}", file=sys.stderr)
        return 2
    for w in draft.warnings:
        print(f"warning: {w}")
    print(f"{len(draft.used)} findings used, {len(draft.warnings)} warnings" + (f"; wrote {out}" if out else "; check only"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
