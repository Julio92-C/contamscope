import pathlib

from conftest import ROUND_AUTHOR

from contamscope_report import cli
from contamscope_report.cli import main, next_round_path


def test_next_round_path():
    assert next_round_path("a/report_round8.docx") == pathlib.Path("a/report_round9.docx")
    assert next_round_path("report.docx") == pathlib.Path("report_round2.docx")


EDITS = f"""
author: {ROUND_AUTHOR}
date: 2026-10-09T12:00:00Z
edits:
  - replace: {{in: "flatten", old: "curves", new: "lines"}}
  - delete_paragraph: {{in: "Redundant bullet"}}
"""


def test_end_to_end(report, tmp_path, capsys):
    edits = tmp_path / "round2.yml"
    edits.write_text(EDITS, encoding="utf-8")
    before = report.read_bytes()
    assert main([str(report), str(edits), "--no-word"]) == 0
    out = tmp_path / "report_round2.docx"
    assert out.exists() and (tmp_path / "report_round2_log.md").exists()
    assert report.read_bytes() == before
    printed = capsys.readouterr().out
    assert "report_round2.docx" in printed and "reject-ours: pass - " in printed
    assert main([str(report), str(edits), "--no-word"]) == 2          # output exists now
    assert "already exists" in capsys.readouterr().err


def test_bad_edits_write_nothing(report, tmp_path, capsys):
    edits = tmp_path / "bad.yml"
    edits.write_text(f"author: {ROUND_AUTHOR}\nedits:\n  - replace: {{in: nowhere, old: a, new: b}}\n",
                     encoding="utf-8")
    assert main([str(report), str(edits), "--no-word"]) == 2
    assert not (tmp_path / "report_round2.docx").exists()
    assert "no paragraph contains 'nowhere'" in capsys.readouterr().err


def test_reused_date_is_refused(report, tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_text("author: Test Author\ndate: 2026-01-01T00:00:00Z\n"
                     "edits:\n  - delete_paragraph: {in: Redundant bullet}\n", encoding="utf-8")
    assert main([str(report), str(edits), "--no-word"]) == 2
    assert "already used" in capsys.readouterr().err


def test_output_equal_to_input_is_refused(report, tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_text(EDITS, encoding="utf-8")
    assert main([str(report), str(edits), "--out", str(report), "--no-word"]) == 2


def test_failed_check_exits_1_and_keeps_output(report, tmp_path, capsys, monkeypatch):
    edits = tmp_path / "e.yml"
    edits.write_text(EDITS, encoding="utf-8")
    real = cli.run_checks
    def failing(*args, **kw):
        c = real(*args, **kw)[0]
        return [type(c)(name="reject-ours", status="fail", detail="forced")]
    monkeypatch.setattr(cli, "run_checks", failing)
    assert main([str(report), str(edits), "--no-word"]) == 1
    assert (tmp_path / "report_round2.docx").exists() and (tmp_path / "report_round2_log.md").exists()
    err = capsys.readouterr().err
    assert "CHECKS FAILED" in err and "report_round2.docx" in err


def test_missing_output_directory_writes_nothing(report, tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_text(EDITS, encoding="utf-8")
    out = tmp_path / "nodir" / "x.docx"
    assert main([str(report), str(edits), "--out", str(out), "--no-word"]) == 2
    assert not out.parent.exists()
    assert "does not exist" in capsys.readouterr().err


def test_output_equal_to_input_leaves_input_unchanged(report, tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_text(EDITS, encoding="utf-8")
    before = report.read_bytes()
    assert main([str(report), str(edits), "--out", str(report), "--no-word"]) == 2
    assert "must be a new file" in capsys.readouterr().err
    assert report.read_bytes() == before


def test_missing_input_is_an_error_not_a_traceback(tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_text(EDITS, encoding="utf-8")
    assert main([str(tmp_path / "nope.docx"), str(edits), "--no-word"]) == 2
    assert capsys.readouterr().err.startswith("error:")


def test_non_utf8_edits_file_is_an_error(report, tmp_path, capsys):
    edits = tmp_path / "e.yml"
    edits.write_bytes(b"author: J\xe9r\xf4me\ndate: 2026-10-09T12:00:00Z\nedits:\n"
                      b"  - delete_paragraph: {in: Redundant bullet}\n")
    assert main([str(report), str(edits), "--no-word"]) == 2
    err = capsys.readouterr().err
    assert err.startswith("error:") and "Traceback" not in err
    assert not (tmp_path / "report_round2.docx").exists()
