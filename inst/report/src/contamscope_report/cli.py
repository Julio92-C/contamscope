"""contamscope-round: apply an edits file to a .docx as tracked changes, in a new versioned file."""
import argparse
import pathlib
import re
import sys
import zipfile

from .docx_io import read_docx, write_docx
from .edits import EditsError, apply_edits, load_edits
from .ooxml import W
from .validate import accepted_diff, revision_counts, revisions, run_checks, write_log


def next_round_path(input_path):
    p = pathlib.Path(input_path)
    m = re.search(r"_round(\d+)$", p.stem)
    stem = f"{p.stem[:m.start()]}_round{int(m.group(1)) + 1}" if m else f"{p.stem}_round2"
    return p.with_name(stem + p.suffix)


def _fail(message):
    print(f"error: {message}", file=sys.stderr)
    return 2


def main(argv=None):
    ap = argparse.ArgumentParser(prog="contamscope-round", description=__doc__)
    ap.add_argument("input", help="the user's latest .docx (never modified)")
    ap.add_argument("edits", help="YAML edits file")
    ap.add_argument("--out", help="output .docx (default: next _roundN name)")
    ap.add_argument("--no-word", action="store_true", help="skip the check that Word opens the file")
    a = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    inp = pathlib.Path(a.input)
    out = pathlib.Path(a.out) if a.out else next_round_path(inp)
    if out.resolve() == inp.resolve():
        return _fail("the output must be a new file, not the input")
    if out.exists():
        return _fail(f"{out} already exists; choose another --out")
    log = out.with_name(out.stem + "_log.md")
    if log.exists():
        return _fail(f"{log} already exists; choose another --out or move the old log")
    try:
        spec = load_edits(a.edits)
        doc = read_docx(inp)
        used = {e.get(W + "date") for e in revisions(doc.root)}
        if spec.date in used:
            raise EditsError([f"date {spec.date} is already used by revisions in {inp.name}; give a new date"])
        work, applied, untracked = apply_edits(doc, spec)
    except EditsError as exc:
        return _fail("no file written:\n  " + "\n  ".join(exc.problems))
    except (OSError, ValueError, zipfile.BadZipFile) as exc:
        return _fail(f"no file written: {exc}")
    if not out.parent.is_dir():
        return _fail(f"no file written: output directory {out.parent} does not exist")
    try:
        write_docx(work, out)
    except OSError as exc:
        out.unlink(missing_ok=True)           # out did not exist before this run
        return _fail(f"no file written: {exc}")
    checks = run_checks(inp, out, spec.author, spec.date, word=not a.no_word)
    print(f"{out}\n{log}\n{len(applied)} tracked edit(s), {len(untracked)} untracked, author {spec.author}")
    for c in checks:
        print(f"  {c.name}: {c.status} - {c.detail}")
    try:
        after = read_docx(out).root
        write_log(log, input_path=inp, output_path=out, author=spec.author, date=spec.date, applied=applied,
                  untracked=untracked, checks=checks, counts=revision_counts(after),
                  diff=accepted_diff(doc.root, after))
    except OSError as exc:
        print(f"error: {exc}; the output was written and is kept: {out}", file=sys.stderr)
        return 1
    failed = [c.name for c in checks if c.status == "fail"]
    if failed:
        print(f"CHECKS FAILED ({', '.join(failed)}); the file is kept for inspection: {out}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
