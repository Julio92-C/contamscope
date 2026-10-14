"""Text views of a document with revisions accepted or rejected, the revision census, and the round checks."""
import difflib
import pathlib
import shutil
import subprocess
import sys
from collections import Counter
from dataclasses import dataclass

from .docx_io import read_docx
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
    """Sort the revisions new in `after_root` into ours, splits and foreign.

    ours: author and date of this round.
    splits: copies of an earlier revision made when its run was cut in
        two. Only w:ins and w:rPrChange are copied, so a split has the
        same tag, author and date as an earlier revision.
    foreign: anything else (e.g. a new w:del under an old key).
    """
    old_ids = {e.get(W + "id") for e in revisions(before_root)}
    old_keys = {(e.tag, e.get(W + "author"), e.get(W + "date")) for e in revisions(before_root)}
    ours, splits, foreign = [], [], []
    for e in revisions(after_root):
        if e.get(W + "id") in old_ids:
            continue
        key = (e.get(W + "author"), e.get(W + "date"))
        if key == (author, date):
            ours.append(e)
        elif (e.tag,) + key in old_keys:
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


@dataclass
class Check:
    name: str
    status: str   # pass | fail | skipped
    detail: str = ""


def _ids(revs):
    return {e.get(W + "id") for e in revs}


def revision_counts(root):
    return Counter(e.get(W + "author") for e in revisions(root))


def _structure(root):
    revs = revisions(root)
    missing = [e for e in revs if not all(e.get(W + k) for k in ("id", "author", "date"))]
    ids = [e.get(W + "id") for e in revs]
    dupes = sorted(i for i, n in Counter(ids).items() if n > 1)
    problems = []
    if missing:
        problems.append(f"{len(missing)} revision(s) without id, author or date")
    if dupes:
        problems.append(f"duplicate revision ids: {', '.join(dupes[:5])}")
    return problems


def _pandoc(input_path, output_path):
    exe = shutil.which("pandoc")
    if not exe:
        return Check("pandoc", "skipped", "pandoc not found")
    texts = []
    for path in (input_path, output_path):
        try:
            res = subprocess.run([exe, "--track-changes=reject", "-t", "plain", "--wrap=none", str(path)],
                                 capture_output=True, text=True, encoding="utf-8", timeout=120)
        except (subprocess.TimeoutExpired, OSError) as exc:
            return Check("pandoc", "fail", f"pandoc did not run: {exc}")
        if res.returncode != 0:
            return Check("pandoc", "fail", f"pandoc could not read {path}: {res.stderr.strip()[:200]}")
        texts.append(res.stdout)
    same = texts[0] == texts[1]
    return Check("pandoc", "pass" if same else "fail",
                 "reject-all text identical" if same else "pandoc reject-all text differs from the input")


WORD_SCRIPT = r"""
try { $w = New-Object -ComObject Word.Application } catch { Write-Output 'NOWORD'; exit 0 }
try {
  $w.Visible = $false
  $w.DisplayAlerts = 0
  $d = $w.Documents.Open('{path}', $false, $true)
  Write-Output ("OK " + $d.Revisions.Count)
  $d.Close($false)
} catch { Write-Output ("FAIL " + $_.Exception.Message) } finally { $w.Quit() }
"""


def _word(output_path, enabled):
    if not enabled:
        return Check("word", "skipped", "--no-word")
    if sys.platform != "win32":
        return Check("word", "skipped", "Word check runs on Windows only")
    full = pathlib.Path(output_path).resolve()
    script = WORD_SCRIPT.replace("{path}", str(full).replace("'", "''"))
    try:
        res = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", script],
                             capture_output=True, text=True, timeout=180)
    except subprocess.TimeoutExpired:
        return Check("word", "fail",
                     f"Word did not respond within 180 s. A hidden Word process may still be running and holding "
                     f"{full.name} open; close it (Task Manager) before using or deleting the file.")
    except OSError as exc:
        return Check("word", "fail", f"Word check did not run: {exc}")
    out = res.stdout.strip().splitlines()[-1] if res.stdout.strip() else ""
    if out == "NOWORD":
        return Check("word", "skipped", "Word is not installed")
    if out.startswith("OK"):
        return Check("word", "pass", f"Word opened the file ({out[3:]} revisions as Word counts them)")
    return Check("word", "fail", out or res.stderr.strip()[:200])


def run_checks(input_path, output_path, author, date, word=True):
    before, after = read_docx(input_path).root, read_docx(output_path).root
    ours, _splits, foreign = classify(before, after, author, date)
    checks = []
    same = reject_ids(after, _ids(ours)) == accept_all(before)
    checks.append(Check("reject-ours", "pass" if same else "fail",
                        f"rejecting the {len(ours)} new revision(s) gives back the input text" if same
                        else "rejecting the new revisions does NOT give back the input text"))
    same = reject_all(after) == reject_all(before)
    checks.append(Check("reject-all", "pass" if same else "fail",
                        "reject-all text equals the input's" if same else "reject-all text differs from the input's"))
    problems = [f"new revision by {e.get(W + 'author')!r} dated {e.get(W + 'date')}" for e in foreign]
    c_before, c_after = chars_by_revision_key(before), chars_by_revision_key(after)
    for key in set(c_before) | set(c_after):
        if key != (author, date) and c_before[key] != c_after[key]:
            problems.append(f"text inserted by {key[0]!r} ({key[1]}) changed length")
    if not ours:
        problems.append(f"no revision by {author!r} dated {date}")
    checks.append(Check("author", "fail" if problems else "pass",
                        "; ".join(problems) if problems else f"{len(ours)} new revision(s), all by {author}"))
    problems = _structure(after)
    checks.append(Check("structure", "fail" if problems else "pass", "; ".join(problems) or "revisions well formed"))
    checks.append(_pandoc(input_path, output_path))
    checks.append(_word(output_path, word))
    return checks


def accepted_diff(input_root, output_root):
    """Changed lines of the accepted text. Only the two file-header lines and the @@ hunk headers are dropped:
    content lines always start with +, - or a space, so they cannot be mistaken for headers."""
    lines = list(difflib.unified_diff(accept_all(input_root).split("\n"),
                                      accept_all(output_root).split("\n"), lineterm="", n=0))
    return [line for line in lines[2:] if not line.startswith("@@")]


def _cell(text):
    return str(text).replace("|", "\\|").replace("\r", " ").replace("\n", " ")


def write_log(path, *, input_path, output_path, author, date, applied, untracked, checks, counts, diff):
    lines = ["# Round log", "", f"- Input: `{input_path}`", f"- Output: `{output_path}`",
             f"- Author: {author}", f"- Date: {date}", "", "## Edits (tracked)", ""]
    lines += applied or ["(none)"]
    lines += ["", "## Untracked changes", ""] + (untracked or ["(none)"])
    lines += ["", "## Revisions in the output, by author", "", "| Author | Revisions |", "|---|---|"]
    lines += [f"| {a} | {n} |" for a, n in sorted(counts.items())]
    lines += ["", "## Checks", "", "| Check | Result | Detail |", "|---|---|---|"]
    lines += [f"| {_cell(c.name)} | {_cell(c.status)} | {_cell(c.detail)} |" for c in checks]
    fence = "````" if any("```" in line for line in diff) else "```"
    lines += ["", "## Accepted text: changes against the input", "", fence + "diff"] + diff + [fence, ""]
    pathlib.Path(path).write_text("\n".join(lines), encoding="utf-8")
