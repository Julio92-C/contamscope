import zipfile

from contamscope_report.docx_io import DOCUMENT, copy_docx, read_docx, write_docx
from contamscope_report.ooxml import W, el, live_runs, live_text, normalise_runs, paragraphs, rpr_set


def test_round_trip_keeps_entries_and_text(report, tmp_path):
    doc = read_docx(report)
    out = tmp_path / "copy.docx"
    write_docx(doc, out)
    with zipfile.ZipFile(report) as a, zipfile.ZipFile(out) as b:
        assert a.namelist() == b.namelist()
        for name in a.namelist():
            if name != DOCUMENT:
                assert a.read(name) == b.read(name)
    again = read_docx(out)
    assert [live_text(p) for p in paragraphs(again.root)] == [live_text(p) for p in paragraphs(doc.root)]


def test_copy_is_independent(report):
    doc = read_docx(report)
    twin = copy_docx(doc)
    paragraphs(twin.root)[0].getparent().remove(paragraphs(twin.root)[0])
    assert len(paragraphs(doc.root)) == len(paragraphs(twin.root)) + 1


def test_rpr_set_keeps_schema_order():
    rpr = el("rPr")
    rpr_set(rpr, "color", val="FF0000")
    rpr_set(rpr, "b")
    rpr_set(rpr, "i")
    rpr_set(rpr, "color", val="0000FF")
    assert [c.tag.replace(W, "") for c in rpr] == ["b", "i", "color"]
    assert rpr.find(W + "color").get(W + "val") == "0000FF"


def test_normalise_runs_splits_multi_content_runs():
    p, r = el("p"), el("r")
    for tag, text in (("t", "a"), ("tab", None), ("t", "b")):
        c = el(tag)
        if text:
            c.text = text
        r.append(c)
    p.append(r)
    normalise_runs(p)
    assert len(p.findall(W + "r")) == 3
    assert live_text(p) == "ab"


def test_live_runs_skip_deleted_text():
    p = el("p")
    keep, gone, d = el("r"), el("r"), el("del", id=1, author="x", date="2026-01-01T00:00:00Z")
    t = el("t"); t.text = "kept"; keep.append(t)
    t = el("t"); t.text = "gone"; gone.append(t)
    d.append(gone)
    p.extend([keep, d])
    assert [r is keep for r in live_runs(p)] == [True]
