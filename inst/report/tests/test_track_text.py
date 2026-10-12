import pytest
from conftest import AUTHOR, EARLIER, ROUND_AUTHOR, ROUND_DATE

from contamscope_report.docx_io import copy_docx, read_docx
from contamscope_report.locate import find_paragraph, find_span
from contamscope_report.ooxml import W
from contamscope_report.track import EditError, Tracker, colour_hex
from contamscope_report.validate import accept_all, chars_by_revision_key, classify, reject_all, reject_ids


def edited(report, fn, author=ROUND_AUTHOR):
    before = read_docx(report)
    after = copy_docx(before)
    fn(after.root, Tracker(after.root, author, ROUND_DATE))
    ours, splits, foreign = classify(before.root, after.root, author, ROUND_DATE)
    assert not foreign
    ids = {e.get(W + "id") for e in ours}
    assert ids, "no revision was made"
    assert reject_ids(after.root, ids) == accept_all(before.root)
    assert reject_all(after.root) == reject_all(before.root)
    return before, after


def lines(root):
    return accept_all(root).split("\n")


def test_replace_across_runs(report):
    def fn(root, tr):
        p = find_paragraph(root, "flatten")
        tr.replace(p, *find_span(p, "curves flatten"), "lines level")
    _, after = edited(report, fn)
    assert "The lines level well before the depth cut-off." in lines(after.root)
    dels = list(after.root.iter(W + "del"))
    assert all(d.get(W + "author") == ROUND_AUTHOR for d in dels)


def test_replace_with_markup(report):
    def fn(root, tr):
        p = find_paragraph(root, "more abundant")
        tr.replace(p, *find_span(p, "more abundant in"), "a larger share of the reads in")
        q = find_paragraph(root, "Redundant bullet")
        tr.replace(q, *find_span(q, "Redundant"), "*E. coli* **bold**")
    _, after = edited(report, fn)
    assert "Tissue signal versus control signal: Escherichia is a larger share of the reads in the controls." in lines(after.root)
    assert "E. coli bold bullet to delete." in lines(after.root)
    new_runs = [r for ins in after.root.iter(W + "ins") if ins.get(W + "date") == ROUND_DATE for r in ins]
    italic = [r for r in new_runs if r.find(f"{W}rPr/{W}i") is not None]
    bold = [r for r in new_runs if r.find(f"{W}rPr/{W}b") is not None]
    assert [r.findtext(W + "t") for r in italic] == ["E. coli"]
    assert [r.findtext(W + "t") for r in bold] == ["bold"]


def test_replace_inside_earlier_insertion_nests_the_deletion(report):
    def fn(root, tr):
        p = find_paragraph(root, "Earlier text")
        tr.replace(p, *find_span(p, "by the author"), "by Julio")
    before, after = edited(report, fn, author=AUTHOR)
    assert "Earlier text inserted by Julio earlier ends here." in lines(after.root)
    nested = [d for d in after.root.iter(W + "del") if d.getparent().tag == W + "ins"]
    assert len(nested) == 1
    earlier = [i for i in after.root.iter(W + "ins") if i.get(W + "date") == EARLIER]
    assert len(earlier) == 2                     # the earlier insertion was split around the new one
    assert chars_by_revision_key(after.root)[(AUTHOR, EARLIER)] == chars_by_revision_key(before.root)[(AUTHOR, EARLIER)]


def test_insert_after_span(report):
    def fn(root, tr):
        p = find_paragraph(root, "more abundant")
        tr.insert(p, find_span(p, "more abundant")[1], " (by share)", colour=colour_hex("red"))
    _, after = edited(report, fn)
    assert "Tissue signal versus control signal: Escherichia is more abundant (by share) in the controls." in lines(after.root)
    colours = [c.get(W + "val") for c in after.root.iter(W + "color")]
    assert "FF0000" in colours


def test_colour_hex():
    assert colour_hex("red") == "FF0000"
    assert colour_hex("00b050") == "00B050"
    assert colour_hex(None) is None
    with pytest.raises(EditError, match="unknown colour"):
        colour_hex("crimson")


def test_escaped_asterisks_in_runs(report):
    def fn(root, tr):
        p = find_paragraph(root, "more abundant")
        tr.replace(p, *find_span(p, "more abundant"), r"p \* n and 2 \* k")
    _, after = edited(report, fn)
    text_content = lines(after.root)
    assert any(r"p * n and 2 * k" in line for line in text_content)
    # Verify no italic runs were created from escaped asterisks
    new_runs = [r for ins in after.root.iter(W + "ins") if ins.get(W + "date") == ROUND_DATE for r in ins]
    italic = [r for r in new_runs if r.find(f"{W}rPr/{W}i") is not None]
    assert len(italic) == 0


def test_escaped_asterisks_with_markup(report):
    def fn(root, tr):
        p = find_paragraph(root, "more abundant")
        tr.replace(p, *find_span(p, "more abundant"), r"*E. coli* \* note")
    _, after = edited(report, fn)
    new_runs = [r for ins in after.root.iter(W + "ins") if ins.get(W + "date") == ROUND_DATE for r in ins]
    # Should have exactly one italic run for "E. coli"
    italic = [r for r in new_runs if r.find(f"{W}rPr/{W}i") is not None]
    assert [r.findtext(W + "t") for r in italic] == ["E. coli"]
    # The note text should contain the literal asterisk
    note_texts = [r.findtext(W + "t") for r in new_runs if " note" in (r.findtext(W + "t") or "")]
    assert any("*" in text for text in note_texts if text)


def test_insert_with_empty_text(report):
    def fn(root, tr):
        p = find_paragraph(root, "more abundant")
        e = find_span(p, "more abundant")[1]
        tr.insert(p, e, "")
    with pytest.raises(EditError, match="nothing to insert"):
        edited(report, fn)
