import datetime

import pytest
from conftest import ROUND_AUTHOR, tiny_png

from contamscope_report.docx_io import image_part, read_docx
from contamscope_report.edits import EditsError, apply_edits, load_edits
from contamscope_report.locate import find_figure
from contamscope_report.ooxml import R, W, el
from contamscope_report.track import Tracker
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


def test_double_quoted_escaped_asterisk(tmp_path):
    text = (
        f"author: {ROUND_AUTHOR}\n"
        "date: 2026-10-09T12:00:00Z\n"
        "edits:\n"
        '  - replace: {in: "flatten", old: "curves", new: "x \\\\* y"}\n'
    )
    spec = load_edits(write(tmp_path, text))
    new = spec.edits[0][1]["new"]
    assert new == r"x \* y"
    runs = Tracker(el("document"), "A", "2026-10-09T12:00:00Z").runs_for(new)
    assert "".join(t.text for r in runs for t in r.iter(W + "t")) == "x * y"
    assert not any(r.find(f"{W}rPr/{W}i") is not None for r in runs)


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
    part = image_part(doc, find_figure(doc.root, "Figure 3").get(R + "embed"))
    assert doc.parts[part] == tiny_png()
    assert work.parts[part] == tiny_png((0, 0, 255))
    for tag in ("ins", "del"):
        for node in work.root.iter(W + tag):
            if node.get(W + "id") and node.get(W + "author") != "Test Author":
                assert node.get(W + "author") == ROUND_AUTHOR
                assert node.get(W + "date") == "2026-10-09T12:00:00Z"
    new_p = next(p for p in work.root.iter(W + "p") if "New text." in "".join(p.itertext()))
    assert any(r.find(f"{W}rPr/{W}color").get(W + "val") == "FF0000" for r in new_p.iter(W + "r")
               if r.find(f"{W}rPr/{W}color") is not None)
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


def one_edit(line):
    return f"author: {ROUND_AUTHOR}\nedits:\n  - {line}\n"


def test_figure_extension_mismatch(report, tmp_path):
    (tmp_path / "new.jpg").write_bytes(tiny_png())
    text = one_edit('figure: {caption: "Figure 3", new: new.jpg}')
    with pytest.raises(EditsError, match=r"edit 1 \(figure\).*\.png.*\.jpg"):
        apply_edits(read_docx(report), load_edits(write(tmp_path, text)))


def test_figure_missing_file(report, tmp_path):
    text = one_edit('figure: {caption: "Figure 3", new: missing.png}')
    with pytest.raises(EditsError) as err:
        apply_edits(read_docx(report), load_edits(write(tmp_path, text)))
    assert err.value.problems[0].startswith("edit 1 (figure):")


def test_malformed_yaml(tmp_path):
    with pytest.raises(EditsError, match=r"edits\.yml: not valid YAML"):
        load_edits(write(tmp_path, "author: [unclosed\nedits: {"))


def test_top_level_list(tmp_path):
    with pytest.raises(EditsError, match="must be a mapping with author, date and edits"):
        load_edits(write(tmp_path, "- a\n- b\n"))


def test_text_fields_types(tmp_path):
    ok = load_edits(write(tmp_path, "author: A B\nedits:\n  - replace: {in: x, old: 2024, new: }\n"))
    args = ok.edits[0][1]
    assert args["old"] == "2024" and args["new"] is None
    bad = ("author: A B\nedits:\n  - recolour: {in: [a, b], colour: red, text: yes}\n"
           "  - replace: {in: x, old: y, new: z, 5: q}\n")
    with pytest.raises(EditsError) as err:
        load_edits(write(tmp_path, bad))
    text = "\n".join(err.value.problems)
    assert "edit 1 (recolour): in must be text (put quotes round it)" in text
    assert "edit 1 (recolour): text must be text (put quotes round it)" in text
    assert "edit 2 (replace): unknown field(s) 5" in text


def test_edits_are_matched_in_file_order(report, tmp_path):
    text = (f"author: {ROUND_AUTHOR}\ndate: 2026-10-09T12:00:00Z\nedits:\n"
            '  - replace: {in: "Tissue signal", old: "Tissue", new: "Lung"}\n'
            '  - replace: {in: "Tissue signal", old: "control signal", new: "blank signal"}\n')
    # the second `in` ("Tissue signal") no longer matches after the first edit changed "Tissue"
    with pytest.raises(EditsError) as err:
        apply_edits(read_docx(report), load_edits(write(tmp_path, text)))
    assert [p.split(":")[0] for p in err.value.problems] == ["edit 2 (replace)"]
    text = text.replace('in: "Tissue signal", old: "control', 'in: "versus control", old: "control')
    work, applied, _ = apply_edits(read_docx(report), load_edits(write(tmp_path, text)))
    assert len(applied) == 2 and "Lung signal versus blank signal" in accept_all(work.root)


def test_recolour_nth_needs_text(tmp_path):
    text = one_edit('recolour: {in: "Plain interpretation", colour: red, nth: 2}')
    with pytest.raises(EditsError, match=r"edit 1 \(recolour\): nth needs text"):
        load_edits(write(tmp_path, text))
