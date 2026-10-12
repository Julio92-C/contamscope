import pytest

from contamscope_report.docx_io import read_docx
from contamscope_report.locate import (LocateError, cell_text, find_caption, find_cell, find_figure,
                                       find_paragraph, find_span, find_table, run_ending_at, runs_in_span)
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
