import shutil
import subprocess

from conftest import AUTHOR, ROUND_AUTHOR, ROUND_DATE

from contamscope_report.docx_io import copy_docx, read_docx, write_docx
from contamscope_report.locate import find_paragraph, find_span
from contamscope_report.ooxml import W, live_runs
from contamscope_report.track import Tracker
from contamscope_report import validate
from contamscope_report.validate import accepted_diff, revision_counts, run_checks, write_log, revisions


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


def failed(checks):
    return {c.name for c in checks if c.status == "fail"}


def test_structure_fails_for_revision_without_author(report, tmp_path):
    def noauthor(root, tr):
        good(root, tr)
        rev = [e for e in revisions(root) if e.get(W + "author") == ROUND_AUTHOR][0]
        del rev.attrib[W + "author"]
    out = make_round(report, tmp_path, noauthor)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    assert statuses(checks)["structure"] == "fail"
    assert "without id, author or date" in [c for c in checks if c.name == "structure"][0].detail


def test_structure_fails_for_duplicate_ids(report, tmp_path):
    def dupe(root, tr):
        good(root, tr)
        new = [e for e in revisions(root) if e.get(W + "author") == ROUND_AUTHOR]
        new[0].set(W + "id", new[1].get(W + "id"))
    out = make_round(report, tmp_path, dupe)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    assert statuses(checks)["structure"] == "fail"
    assert "duplicate revision ids" in [c for c in checks if c.name == "structure"][0].detail


def test_author_fails_when_no_round_revision(report, tmp_path):
    out = tmp_path / "same.docx"
    shutil.copyfile(report, out)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    assert failed(checks) == {"author"}
    assert "no revision by" in [c for c in checks if c.name == "author"][0].detail


def test_author_fails_when_other_authors_insertion_changes_length(report, tmp_path):
    def tamper(root, tr):
        good(root, tr)
        ins = [e for e in root.iter(W + "ins") if e.get(W + "author") == AUTHOR][0]
        ins.find(f".//{W}t").text += " and more"
    out = make_round(report, tmp_path, tamper)
    checks = run_checks(report, out, ROUND_AUTHOR, ROUND_DATE, word=False)
    assert statuses(checks)["author"] == "fail"
    assert "changed length" in [c for c in checks if c.name == "author"][0].detail


def test_diff_keeps_lines_starting_with_dashes_and_pluses(report):
    root = read_docx(report).root
    work = copy_docx(read_docx(report))
    tr = Tracker(work.root, ROUND_AUTHOR, ROUND_DATE)
    p = find_paragraph(work.root, "Plain interpretation")
    tr.replace(p, *find_span(p, "Plain"), "-- Dashed")
    p = find_paragraph(work.root, "strategies are compared")
    tr.replace(p, *find_span(p, "The"), "++Plus")
    diff = accepted_diff(root, work.root)
    assert "-Plain interpretation paragraph to recolour." in diff
    assert any(line.startswith("+-- Dashed") for line in diff)
    assert any(line.startswith("+++Plus") for line in diff)
    assert any(line.startswith("-The strategies") for line in diff)
    assert not any(line.startswith("@@") for line in diff)


def test_write_log_escapes_cells_and_fences(report, tmp_path):
    log = tmp_path / "log.md"
    checks = [validate.Check("x", "fail", "a | b\nc")]
    write_log(str(log), input_path="i", output_path="o", author="a", date="d", applied=[], untracked=[],
              checks=checks, counts={}, diff=["+``` code"])
    text = log.read_text(encoding="utf-8")
    assert "a \\| b c" in text
    assert "````diff" in text


def test_pandoc_failures_reported(monkeypatch):
    monkeypatch.setattr(validate.shutil, "which", lambda name: None)
    assert validate._pandoc("a", "b").status == "skipped"
    monkeypatch.setattr(validate.shutil, "which", lambda name: "/fake/pandoc")

    def boom(*a, **k):
        raise subprocess.TimeoutExpired("pandoc", 120)
    monkeypatch.setattr(validate.subprocess, "run", boom)
    check = validate._pandoc("a", "b")
    assert check.status == "fail" and "pandoc did not run" in check.detail


def fake_word(monkeypatch, stdout=None, exc=None):
    monkeypatch.setattr(validate.sys, "platform", "win32")

    def run(*a, **k):
        if exc:
            raise exc
        return subprocess.CompletedProcess(a, 0, stdout=stdout, stderr="")
    monkeypatch.setattr(validate.subprocess, "run", run)


def test_word_outcomes(monkeypatch, tmp_path):
    out = tmp_path / "report_round2.docx"
    fake_word(monkeypatch, "NOWORD\n")
    assert validate._word(out, True).status == "skipped"
    fake_word(monkeypatch, "OK 3\n")
    c = validate._word(out, True)
    assert c.status == "pass" and "3" in c.detail
    fake_word(monkeypatch, "FAIL boom\n")
    assert validate._word(out, True).status == "fail"
    fake_word(monkeypatch, exc=subprocess.TimeoutExpired("powershell", 180))
    c = validate._word(out, True)
    assert c.status == "fail" and "hidden Word process" in c.detail and "report_round2.docx" in c.detail
    assert "DisplayAlerts = 0" in validate.WORD_SCRIPT
