import io

import docx
import pytest

from conftest import tiny_png

from contamscope_report.docx_io import read_docx
from contamscope_report.locate import (LocateError, cell_text, find_caption, find_cell, find_figure,
                                       find_paragraph, find_span, find_table, run_ending_at, runs_in_span, split_run)
from contamscope_report.ooxml import A, live_text, run_text


@pytest.fixture
def root(report):
    return read_docx(report).root


def test_find_paragraph_unique_missing_and_ambiguous(root):
    assert live_text(find_paragraph(root, "flatten")).startswith("The curves")
    with pytest.raises(LocateError, match="no paragraph contains"):
        find_paragraph(root, "not in the document")
    with pytest.raises(LocateError, match="2 paragraphs contain"):
        find_paragraph(root, "Table 6")


def test_find_caption_prefers_paragraph_starting_with_snippet(root):
    assert live_text(find_caption(root, "Table 6")).startswith("Table 6. Strategies")


def test_find_span_counts_and_nth(root):
    p = find_paragraph(root, "repeated word")
    with pytest.raises(LocateError, match="occurs 2 times"):
        find_span(p, "the")
    assert find_span(p, "the", nth=1) == (8, 11)
    with pytest.raises(LocateError, match="nth"):
        find_span(p, "the", nth=2)


def test_runs_in_span_splits_across_runs(root):
    p = find_paragraph(root, "flatten")
    s, e = find_span(p, "curves")
    assert [run_text(r) for r in runs_in_span(p, s, e)] == ["cur", "ves"]
    assert live_text(p) == "The curves flatten well before the depth cut-off."


def test_run_ending_at(root):
    p = find_paragraph(root, "more abundant")
    _, e = find_span(p, "more abundant")
    assert run_text(run_ending_at(p, e)).endswith("more abundant")


def test_find_table_and_cell(root):
    tbl = find_table(root, "Table 6")
    assert cell_text(find_cell(tbl, "applied to both", "Note")) == "with the current references"
    assert cell_text(find_cell(tbl, "applied to both", 2)) == "as A, applied to both platforms"
    with pytest.raises(LocateError, match="rows contain"):
        find_cell(tbl, "as", 1)
    with pytest.raises(LocateError, match="column"):
        find_cell(tbl, "applied to both", 9)


def test_find_figure(root):
    assert find_figure(root, "Figure 3").tag == A + "blip"
    with pytest.raises(LocateError):
        find_figure(root, "repeated word")


def _pic(d):
    d.add_picture(io.BytesIO(tiny_png()))


def test_find_figure_two_stacked_images_is_ambiguous():
    d = docx.Document()
    d.add_paragraph("Intro text.")
    _pic(d)
    _pic(d)
    d.add_paragraph("Figure 9. Two panels.")
    with pytest.raises(LocateError, match="2 images"):
        find_figure(d.element.body, "Figure 9")


def test_find_figure_images_on_both_sides_is_ambiguous():
    d = docx.Document()
    d.add_paragraph("Before text.")
    _pic(d)
    d.add_paragraph("Figure 9. Middle.")
    _pic(d)
    d.add_paragraph("After text.")
    with pytest.raises(LocateError, match="2 images"):
        find_figure(d.element.body, "Figure 9")


def test_find_table_on_both_sides_is_ambiguous():
    d = docx.Document()
    d.add_table(rows=1, cols=1)
    d.add_paragraph("Table 9. Middle.")
    d.add_table(rows=1, cols=1)
    with pytest.raises(LocateError, match="both sides"):
        find_table(d.element.body, "Table 9")


def _blip_ids(d):
    return [b for b in d.element.body.iter(A + "blip")]


def test_consecutive_figures_with_captions_below():
    d = docx.Document()
    _pic(d)
    d.add_paragraph("Figure 3. First.")
    _pic(d)
    d.add_paragraph("Figure 4. Second.")
    b3, b4 = _blip_ids(d)
    assert find_figure(d.element.body, "Figure 3") is b3
    assert find_figure(d.element.body, "Figure 4") is b4


def test_consecutive_tables_with_captions_above():
    d = docx.Document()
    d.add_paragraph("Table 5. First.")
    t5 = d.add_table(rows=1, cols=1)
    d.add_paragraph("Table 6. Second.")
    t6 = d.add_table(rows=1, cols=1)
    assert find_table(d.element.body, "Table 5") is t5._tbl
    assert find_table(d.element.body, "Table 6") is t6._tbl


def test_image_beyond_intervening_text_is_ignored():
    d = docx.Document()
    _pic(d)
    d.add_paragraph("Some prose between.")
    d.add_paragraph("Figure 7. Caption.")
    _pic(d)
    b_far, b_near = _blip_ids(d)
    assert find_figure(d.element.body, "Figure 7") is b_near


def test_find_span_negative_nth_and_split_run_bounds(root):
    p = find_paragraph(root, "repeated word")
    with pytest.raises(LocateError, match="nth"):
        find_span(p, "the", nth=-1)
    r = p.find(".//{*}r")
    with pytest.raises(ValueError):
        split_run(r, 0)
    with pytest.raises(ValueError):
        split_run(r, len(run_text(r)))
