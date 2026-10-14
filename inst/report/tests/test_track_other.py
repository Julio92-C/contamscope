import pytest
from conftest import ROUND_AUTHOR, ROUND_DATE
from test_track_text import edited, lines

from contamscope_report.docx_io import RELS, copy_docx, image_part, read_docx
from contamscope_report.locate import cell_text, find_cell, find_figure, find_paragraph, find_table
from contamscope_report.ooxml import R, W, el, live_runs
from contamscope_report.track import EditError, Tracker
from contamscope_report.validate import accept_all, classify, reject_all, reject_ids


def _run(text, rpr=None):
    r, t = el("r"), el("t")
    t.text = text
    if rpr is not None:
        r.append(rpr)
    r.append(t)
    return r


def _para_with(text, *ppr_children):
    p = el("p")
    if ppr_children:
        ppr = el("pPr")
        for c in ppr_children:
            ppr.append(c)
        p.append(ppr)
    p.append(_run(text))
    return p


def _para_containing(root, text):
    return next(p for p in root.iter(W + "p") if text in "".join(p.itertext()))


def edited_after_setup(report, setup, fn):
    """Like `edited`, but `setup` first adds untracked fixture content to the document."""
    before = read_docx(report)
    setup(before.root)
    after = copy_docx(before)
    fn(after.root, Tracker(after.root, ROUND_AUTHOR, ROUND_DATE))
    ours, _, foreign = classify(before.root, after.root, ROUND_AUTHOR, ROUND_DATE)
    assert not foreign and ours
    ids = {e.get(W + "id") for e in ours}
    assert reject_ids(after.root, ids) == accept_all(before.root)
    assert reject_all(after.root) == reject_all(before.root)
    return after


def _add_after_flatten(root, p):
    find_paragraph(root, "flatten").addnext(p)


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
    runs = new_p.findall(f"{W}ins/{W}r")
    assert len(runs) == 4 and new_p.findall(W + "r") == []
    assert all(r.getparent().get(W + "author") == ROUND_AUTHOR for r in runs)
    assert all(r.find(f"{W}rPr/{W}color").get(W + "val") == "FF0000" for r in runs)
    assert [r.findtext(W + "t") for r in runs if r.find(f"{W}rPr/{W}b") is not None] == ["A new lead."]


def test_paragraph_after_copies_style_not_section_or_old_mark(report):
    def setup(root):
        mark = el("rPr")
        mark.append(el("b"))
        _add_after_flatten(root, _para_with("styled", el("pStyle", val="ListBullet"), mark, el("sectPr")))

    def fn(root, tr):
        like = find_paragraph(root, "styled")
        tr.paragraph_after(like, like, "Styled new paragraph")
    after = edited_after_setup(report, setup, fn)
    ppr = find_paragraph(after.root, "Styled new paragraph").find(W + "pPr")
    assert ppr.find(W + "pStyle").get(W + "val") == "ListBullet"
    assert ppr.find(W + "sectPr") is None
    mark = ppr.find(W + "rPr")
    assert mark.find(W + "b") is None and mark.find(W + "ins") is not None


def test_paragraph_after_like_without_runs(report):
    def fn(root, tr):
        like = find_paragraph(root, "flatten").getnext()
        tr.paragraph_after(like, like, "From an empty paragraph")
    after = edited_after_setup(report, lambda root: _add_after_flatten(root, el("p")), fn)
    new_p = find_paragraph(after.root, "From an empty paragraph")
    assert new_p.find(f"{W}pPr/{W}rPr/{W}ins") is not None
    assert new_p.find(f"{W}ins/{W}r/{W}rPr") is None


def test_delete_paragraph(report):
    def fn(root, tr):
        tr.delete_paragraph(find_paragraph(root, "Redundant bullet"))
    _, after = edited(report, fn)
    assert not any("Redundant bullet" in s for s in lines(after.root))
    p = _para_containing(after.root, "Redundant bullet")
    runs = list(p.iter(W + "r"))
    assert runs and all(r.getparent().tag == W + "del" and r.getparent().get(W + "author") == ROUND_AUTHOR
                        for r in runs)
    assert p.find(f"{W}pPr/{W}rPr/{W}del").get(W + "author") == ROUND_AUTHOR


def test_delete_paragraph_without_ppr(report):
    def fn(root, tr):
        tr.delete_paragraph(find_paragraph(root, "Bare paragraph"))
    after = edited_after_setup(report, lambda root: _add_after_flatten(root, _para_with("Bare paragraph")), fn)
    p = _para_containing(after.root, "Bare paragraph")
    assert p[0].tag == W + "pPr" and p.find(f"{W}pPr/{W}rPr/{W}del") is not None


def test_delete_paragraph_puts_rpr_before_sectpr(report):
    def fn(root, tr):
        tr.delete_paragraph(find_paragraph(root, "Section end"))
    after = edited_after_setup(
        report, lambda root: _add_after_flatten(root, _para_with("Section end", el("sectPr"))), fn)
    p = _para_containing(after.root, "Section end")
    assert [c.tag for c in p.find(W + "pPr")] == [W + "rPr", W + "sectPr"]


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


def test_recolour_run_without_rpr_and_duplicate_run(report):
    doc = read_docx(report)
    tr = Tracker(doc.root, ROUND_AUTHOR, ROUND_DATE)
    r = _run("bare")
    doc.root.find(W + "body").insert(0, _para_with("x"))
    doc.root.find(W + "body")[0].append(r)
    tr.recolour([r, r], "FF0000")                       # passed twice: changed once
    assert r[0].tag == W + "rPr"
    rpr = r.find(W + "rPr")
    assert [c.tag for c in rpr] == [W + "color", W + "rPrChange"]
    assert len(rpr.find(W + "rPrChange").find(W + "rPr")) == 0


def test_cell(report):
    def fn(root, tr):
        tc = find_cell(find_table(root, "Table 6"), "applied to both", "Note")
        tr.cell(tc, "; combined test")
    _, after = edited(report, fn)
    tc = find_cell(find_table(after.root, "Table 6"), "applied to both", "Note")
    assert cell_text(tc) == "with the current references; combined test"
    added = [t for t in tc.iter(W + "t") if t.text == "; combined test"]
    assert len(added) == 1
    ins = added[0].getparent().getparent()
    assert ins.tag == W + "ins" and ins.get(W + "author") == ROUND_AUTHOR


def test_cell_last_paragraph_without_runs(report):
    tr = Tracker(read_docx(report).root, ROUND_AUTHOR, ROUND_DATE)
    tc = el("tc")
    tc.append(el("p"))
    tr.cell(tc, "added")
    ins = tc.find(f"{W}p/{W}ins")
    assert ins.get(W + "author") == ROUND_AUTHOR
    assert ins.find(f"{W}r/{W}t").text == "added"


def test_cell_without_paragraph(report):
    tr = Tracker(read_docx(report).root, ROUND_AUTHOR, ROUND_DATE)
    with pytest.raises(EditError, match="table cell has no paragraph"):
        tr.cell(el("tc"), "x")


def test_image_part(report):
    doc = read_docx(report)
    blip = find_figure(doc.root, "Figure 3")
    name = image_part(doc, blip.get(R + "embed"))
    assert name.startswith("word/media/") and name.endswith(".png")
    assert name in doc.parts


def _with_rels(doc, rel_xml):
    d = copy_docx(doc)
    d.parts[RELS] = (b'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                     + rel_xml + b"</Relationships>")
    return d


def test_image_part_errors_and_url_decoding(report):
    doc = read_docx(report)
    linked = _with_rels(doc, b'<Relationship Id="rId9" Type="x" Target="http://e/x.png" TargetMode="External"/>')
    with pytest.raises(ValueError, match="linked"):
        image_part(linked, "rId9")
    with pytest.raises(ValueError, match="not found"):
        image_part(linked, "rId404")
    encoded = _with_rels(doc, b'<Relationship Id="rId8" Type="x" Target="media/my%20image.png"/>')
    assert image_part(encoded, "rId8") == "word/media/my image.png"
