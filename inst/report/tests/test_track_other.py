import pytest
from conftest import ROUND_AUTHOR, ROUND_DATE
from test_track_text import edited, lines

from contamscope_report.docx_io import image_part, read_docx
from contamscope_report.locate import cell_text, find_cell, find_figure, find_paragraph, find_table
from contamscope_report.ooxml import R, W, live_runs
from contamscope_report.track import EditError, Tracker
from contamscope_report.validate import accept_all


def test_paragraph_after(report):
    def fn(root, tr):
        anchor = find_paragraph(root, "flatten")
        tr.paragraph_after(anchor, anchor, "**A new lead.** *Escherichia* is kept.", colour="FF0000")
    _, after = edited(report, fn)
    ls = lines(after.root)
    i = ls.index("The curves flatten well before the depth cut-off.")
    assert ls[i + 1] == "A new lead. Escherichia is kept."
    new_p = find_paragraph(after.root, "A new lead")
    assert new_p.find(f"{W}pPr/{W}rPr/{W}ins").get(W + "author") == ROUND_AUTHOR


def test_delete_paragraph(report):
    def fn(root, tr):
        tr.delete_paragraph(find_paragraph(root, "Redundant bullet"))
    _, after = edited(report, fn)
    assert not any("Redundant bullet" in s for s in lines(after.root))


def test_recolour_whole_paragraph_and_refuse_second_change(report):
    doc = read_docx(report)
    tr = Tracker(doc.root, ROUND_AUTHOR, ROUND_DATE)
    p = find_paragraph(doc.root, "Plain interpretation")
    text_before = accept_all(doc.root)
    tr.recolour(live_runs(p), "FF0000")
    assert accept_all(doc.root) == text_before
    for r in live_runs(p):
        assert r.find(f"{W}rPr/{W}color").get(W + "val") == "FF0000"
        change = r.find(f"{W}rPr/{W}rPrChange")
        assert change.get(W + "author") == ROUND_AUTHOR
        assert change.find(f"{W}rPr/{W}color") is None          # the old properties had no colour
    snapshot = [len(list(r.iter())) for r in live_runs(p)]
    with pytest.raises(EditError, match="already has a tracked format change"):
        tr.recolour(live_runs(p), "0000FF")
    assert [len(list(r.iter())) for r in live_runs(p)] == snapshot


def test_cell(report):
    def fn(root, tr):
        tc = find_cell(find_table(root, "Table 6"), "applied to both", "Note")
        tr.cell(tc, "; combined test")
    _, after = edited(report, fn)
    tc = find_cell(find_table(after.root, "Table 6"), "applied to both", "Note")
    assert cell_text(tc) == "with the current references; combined test"


def test_image_part(report):
    doc = read_docx(report)
    blip = find_figure(doc.root, "Figure 3")
    name = image_part(doc, blip.get(R + "embed"))
    assert name.startswith("word/media/") and name.endswith(".png")
    assert name in doc.parts
