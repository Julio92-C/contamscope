import datetime

import pytest
from conftest import ROUND_AUTHOR, tiny_png

from contamscope_report.docx_io import read_docx
from contamscope_report.edits import EditsError, apply_edits, load_edits
from contamscope_report.validate import accept_all

GOOD = f"""
author: {ROUND_AUTHOR}
date: 2026-10-09T12:00:00Z
edits:
  - replace: {{in: "flatten", old: "curves", new: "lines"}}
  - insert: {{in: "more abundant", after: "more abundant", text: " (by share)"}}
  - paragraph_after: {{anchor: "flatten", text: "**Lead.** New text.", colour: red}}
  - delete_paragraph: {{in: "Redundant bullet"}}
  - recolour: {{in: "Plain interpretation", colour: red}}
  - recolour: {{in: "repeated word", text: "the", nth: 2, colour: blue}}
  - cell: {{table: "Table 6", row: "applied to both", column: 3, text: "; combined"}}
  - figure: {{caption: "Figure 3", new: new.png}}
"""


def write(tmp_path, text, name="edits.yml"):
    path = tmp_path / name
    path.write_text(text, encoding="utf-8")
    return path


def test_load_good_file(tmp_path):
    spec = load_edits(write(tmp_path, GOOD))
    assert spec.author == ROUND_AUTHOR
    assert spec.date == "2026-10-09T12:00:00Z"
    assert [k for k, _ in spec.edits][:2] == ["replace", "insert"]
    assert spec.base_dir == tmp_path


def test_schema_problems_are_all_listed(tmp_path):
    bad = """
author: Claude
edits:
  - replace: {in: "x", old: "y"}
  - rename: {in: "x"}
  - insert: {in: "x", after: "y", text: "z", where: 1}
  - replace: {in: "x", old: "y", new: "z", nth: 0}
"""
    with pytest.raises(EditsError) as err:
        load_edits(write(tmp_path, bad))
    text = "\n".join(err.value.problems)
    assert "never Claude" in text
    assert "edit 1 (replace): missing new" in text
    assert "edit 2: unknown edit 'rename'" in text
    assert "edit 3 (insert): unknown field(s) where" in text
    assert "edit 4 (replace): nth must be a whole number from 1" in text


def test_missing_author_and_default_date(tmp_path):
    with pytest.raises(EditsError, match="author is required"):
        load_edits(write(tmp_path, "edits:\n  - delete_paragraph: {in: x}\n"))
    spec = load_edits(write(tmp_path, "author: A B\nedits:\n  - delete_paragraph: {in: x}\n"))
    datetime.datetime.strptime(spec.date, "%Y-%m-%dT%H:%M:%SZ")


def test_apply_all_edits(report, tmp_path):
    (tmp_path / "new.png").write_bytes(tiny_png((0, 0, 255)))
    doc = read_docx(report)
    original = accept_all(doc.root)
    work, applied, untracked = apply_edits(doc, load_edits(write(tmp_path, GOOD)))
    assert accept_all(doc.root) == original                 # input untouched
    text = accept_all(work.root)
    assert "The lines flatten well before the depth cut-off." in text
    assert "Lead. New text." in text
    assert "Redundant bullet" not in text
    assert "with the current references; combined" in text
    assert len(applied) == 7 and len(untracked) == 1
    assert "figure" in untracked[0] and "md5" in untracked[0]


def test_one_bad_edit_changes_nothing(report, tmp_path):
    edits = f"""
author: {ROUND_AUTHOR}
date: 2026-10-09T12:00:00Z
edits:
  - replace: {{in: "flatten", old: "curves", new: "lines"}}
  - replace: {{in: "not in the document", old: "a", new: "b"}}
  - insert: {{in: "repeated word", after: "the", text: "x"}}
  - figure: {{caption: "Figure 3", new: missing.jpg}}
"""
    doc = read_docx(report)
    original = accept_all(doc.root)
    with pytest.raises(EditsError) as err:
        apply_edits(doc, load_edits(write(tmp_path, edits)))
    problems = err.value.problems
    assert [p.split(":")[0] for p in problems] == ["edit 2 (replace)", "edit 3 (insert)", "edit 4 (figure)"]
    assert accept_all(doc.root) == original
