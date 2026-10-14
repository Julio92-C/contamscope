from conftest import AUTHOR, EARLIER

from contamscope_report.docx_io import read_docx
from contamscope_report.ooxml import W, XML, el
from contamscope_report.validate import (accept_all, chars_by_revision_key, classify, reject_all, reject_ids,
                                         revisions)


def _run(text, tag="t"):
    r, t = el("r"), el(tag)
    t.text = text
    t.set(XML + "space", "preserve")
    r.append(t)
    return r


def _body(*ps):
    doc, body = el("document"), el("body")
    body.extend(ps)
    doc.append(body)
    return doc


def test_views_of_earlier_insertion(report):
    root = read_docx(report).root
    assert "Earlier text inserted by the author earlier ends here." in accept_all(root).split("\n")
    assert "Earlier text  ends here." in reject_all(root).split("\n")


def test_deleted_text_and_paragraph_marks():
    p1 = el("p")
    d = el("del", id=1, author="a", date=EARLIER)
    d.append(_run("old", "delText"))
    p1.extend([_run("keep "), d])
    ppr, rpr = el("pPr"), el("rPr")
    rpr.append(el("ins", id=2, author="a", date=EARLIER))
    ppr.append(rpr)
    p2 = el("p")
    p2.append(ppr)
    ins = el("ins", id=3, author="a", date=EARLIER)
    ins.append(_run("new paragraph"))
    p2.append(ins)
    p3 = el("p")
    p3.append(_run("last"))
    root = _body(p1, p2, p3)
    assert accept_all(root) == "keep \nnew paragraph\nlast"
    assert reject_all(root) == "keep old\nlast"
    assert reject_ids(root, {"2", "3"}) == "keep \nlast"


def test_classify_separates_ours_splits_and_foreign():
    before = _body(el("p"))
    before[0][0].append(el("ins", id=1, author=AUTHOR, date=EARLIER))
    after = _body(el("p"))
    p = after[0][0]
    p.append(el("ins", id=1, author=AUTHOR, date=EARLIER))
    p.append(el("ins", id=7, author=AUTHOR, date=EARLIER))           # split piece of id 1
    p.append(el("del", id=8, author="Me", date="2026-10-09T12:00:00Z"))  # ours
    p.append(el("ins", id=9, author="Someone", date=EARLIER))        # foreign
    ours, splits, foreign = classify(before, after, "Me", "2026-10-09T12:00:00Z")
    assert [e.get(W + "id") for e in ours] == ["8"]
    assert [e.get(W + "id") for e in splits] == ["7"]
    assert [e.get(W + "id") for e in foreign] == ["9"]
    assert len(revisions(after)) == 4


def test_chars_by_revision_key(report):
    counts = chars_by_revision_key(read_docx(report).root)
    assert counts[(AUTHOR, EARLIER)] == len("inserted by the author earlier")


def test_classify_split_needs_same_tag_original():
    before = _body(el("p"))
    before[0][0].append(el("ins", id=1, author=AUTHOR, date=EARLIER))
    before[0][0].append(el("rPrChange", id=2, author="Rev", date=EARLIER))
    after = _body(el("p"))
    p = after[0][0]
    p.append(el("ins", id=1, author=AUTHOR, date=EARLIER))
    p.append(el("rPrChange", id=2, author="Rev", date=EARLIER))
    p.append(el("del", id=5, author=AUTHOR, date=EARLIER))          # no earlier w:del: foreign
    p.append(el("rPrChange", id=6, author="Rev", date=EARLIER))     # copy of id 2: split
    p.append(el("rPrChange", id=7, author=AUTHOR, date=EARLIER))    # no earlier rPrChange under this key
    ours, splits, foreign = classify(before, after, "Me", "2026-10-09T12:00:00Z")
    assert ours == []
    assert [e.get(W + "id") for e in splits] == ["6"]
    assert [e.get(W + "id") for e in foreign] == ["5", "7"]
