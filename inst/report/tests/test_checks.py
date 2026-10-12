from conftest import ROUND_AUTHOR, ROUND_DATE

from contamscope_report.docx_io import copy_docx, read_docx, write_docx
from contamscope_report.locate import find_paragraph, find_span
from contamscope_report.ooxml import W, live_runs
from contamscope_report.track import Tracker
from contamscope_report.validate import accepted_diff, revision_counts, run_checks, write_log


def make_round(report, tmp_path, fn, name="out.docx"):
    doc = read_docx(report)
    work = copy_docx(doc)
    fn(work.root, Tracker(work.root, ROUND_AUTHOR, ROUND_DATE))
    out = tmp_path / name
    write_docx(work, out)
    return out


def statuses(checks):
    return {c.name: c.status for c in checks}


def good(root, tr):
    p = find_paragraph(root, "flatten")
    tr.replace(p, *find_span(p, "curves"), "lines")


def test_good_round_passes(report, tmp_path):
    out = make_round(report, tmp_path, good)
    s = statuses(run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False))
    assert s["reject-ours"] == s["reject-all"] == s["author"] == s["structure"] == "pass"
    assert s["word"] == "skipped"
    assert s["pandoc"] in ("pass", "skipped")


def test_untracked_change_fails_reject_checks(report, tmp_path):
    def sneaky(root, tr):
        good(root, tr)
        live_runs(find_paragraph(root, "Redundant bullet"))[0].find(W + "t").text = "Changed without tracking."
    out = make_round(report, tmp_path, sneaky)
    s = statuses(run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False))
    assert s["reject-ours"] == "fail" and s["reject-all"] == "fail"


def test_foreign_author_fails(report, tmp_path):
    def other(root, tr):
        good(root, tr)
        Tracker(root, "Someone Else", ROUND_DATE).delete_paragraph(find_paragraph(root, "Redundant bullet"))
    out = make_round(report, tmp_path, other)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    assert statuses(checks)["author"] == "fail"
    assert "Someone Else" in [c for c in checks if c.name == "author"][0].detail


def test_log_and_diff(report, tmp_path):
    out = make_round(report, tmp_path, good)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    diff = accepted_diff(read_docx(report).root, read_docx(out).root)
    assert any(line.startswith("+The lines flatten") for line in diff)
    log = tmp_path / "out_log.md"
    write_log(log, input_path=report, output_path=out, author=ROUND_AUTHOR, date=ROUND_DATE,
              applied=["1. replace: 'curves' -> 'lines'"], untracked=[], checks=checks,
              counts=revision_counts(read_docx(out).root), diff=diff)
    text = log.read_text(encoding="utf-8")
    for needle in ("# Round log", ROUND_AUTHOR, "1. replace", "| reject-ours | pass |", "+The lines flatten"):
        assert needle in text
