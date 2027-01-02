"""contamscope-draft on toy findings and figures (no real data)."""
import csv
import json

import docx
import pytest

from conftest import tiny_png
from contamscope_report import cli
from contamscope_report.draft import DraftError, build, main

FINDINGS = [
    {"id": "c1|Normal|libraries", "value": 47, "unit": "libraries", "verified": True},
    {"id": "c1|Normal|median_reads", "value": 104565, "unit": "reads", "verified": True},
    {"id": "c1|Normal|top_genus", "value": "Streptococcus", "unit": "genus", "verified": True},
    {"id": "c1|Normal|top_genus_pct", "value": 23.45678, "unit": "% mean relative abundance", "verified": True},
    {"id": "c1|Cancer|median_reads", "value": 54847.5, "unit": "reads", "verified": True},
    {"id": "robust|x", "value": "robust", "unit": "verdict", "verified": None},
    {"id": "bad|x", "value": 3, "unit": "genera", "verified": False},
    {"id": "na|x", "value": None, "unit": "holds per patient", "verified": None},
    {"id": "dec|species", "value": 4, "unit": "species", "verified": True},
]
FIGS = [
    {"id": "01", "stage": "1", "platform": "ONT", "file": "01_rarefaction_ONT.png", "data_file": "",
     "title": "ONT: Rarefaction of tissue libraries", "caption": "One line per library.", "status": "written", "reason": ""},
    {"id": "12", "stage": "2", "platform": "NA", "file": "12_cross_platform.png", "data_file": "",
     "title": "Agreement between platforms", "caption": "A and B.", "status": "written", "reason": ""},
    {"id": "05", "stage": "1", "platform": "ONT", "file": "05_top_genera_ONT.png", "data_file": "",
     "title": "ONT: Top genera", "caption": "NA", "status": "written", "reason": ""},
    {"id": "05", "stage": "1", "platform": "ONT", "file": "05_top_genera_ONT_p2.png", "data_file": "",
     "title": "ONT: Top genera", "caption": "Second part.", "status": "written", "reason": ""},
    {"id": "11", "stage": "2", "platform": "ONT", "file": "", "data_file": "", "title": "Species",
     "caption": "", "status": "skipped", "reason": "no species rank in any classification"},
]
BODY = """# Results
The Normal group has {{c1|Normal|libraries}} libraries (median {{c1|Normal|median_reads}} reads, {{c1|Cancer|median_reads}} in Cancer); \
its top genus is {{c1|Normal|top_genus}} at {{c1|Normal|top_genus_pct:.1f}}% and **{{c1|Normal|top_genus_pct:.0f}}**.

![01 ONT]

Table: Verdicts for *Streptococcus*
| Statement | Verdict |
|---|---|
| top genus | {{robust|x}} |

- first bullet with \\* a literal asterisk

*Biological interpretation.* Oral taxa may be resident.

[red] Also red.

<!-- a note that must not appear -->

## Synthesis
Both platforms agree.

![12]
"""


def make(tmp_path, body=BODY, front="title: Toy report\nauthors: [A. Author, B. Author]\n"):
    (tmp_path / "findings.json").write_text(json.dumps(FINDINGS), encoding="utf-8")
    figs = tmp_path / "figures"
    figs.mkdir(exist_ok=True)
    with open(figs / "figures.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(FIGS[0]))
        w.writeheader()
        w.writerows(FIGS)
    for f in ("01_rarefaction_ONT.png", "12_cross_platform.png", "05_top_genera_ONT.png", "05_top_genera_ONT_p2.png"):
        (figs / f).write_bytes(tiny_png())
    src = tmp_path / "draft_source.md"
    src.write_text(f"---\n{front}findings: findings.json\nfigures: figures/figures.csv\n---\n{body}", encoding="utf-8")
    return src


def paras(path):
    return docx.Document(str(path)).paragraphs


def test_values_markup_figures_and_tables(tmp_path):
    draft, out = build(make(tmp_path))
    d = docx.Document(out)
    text = "\n".join(p.text for p in d.paragraphs)
    assert "has 47 libraries (median 104,565 reads, 54,847.5 in Cancer)" in text
    assert "Streptococcus at 23.5% and 23." in text
    assert "a note that must not appear" not in text
    assert "\\*" not in text and "with * a literal" in text
    p = next(p for p in d.paragraphs if "top genus is" in p.text)
    assert [r.italic for r in p.runs if r.text == "Streptococcus"] == [True]
    assert [r.bold for r in p.runs if r.text == "23"] == [True]
    reds = [p for p in d.paragraphs if p.runs and all(r.font.color.rgb is not None and str(r.font.color.rgb) == "FF0000" for r in p.runs)]
    assert [p.text for p in reds] == ["Biological interpretation. Oral taxa may be resident.", "Also red."]
    caps = [p.text for p in d.paragraphs if p.style.name == "Caption"]
    assert caps == ["Figure 1. ONT: Rarefaction of tissue libraries. One line per library.",
                    "Table 1. Verdicts for Streptococcus", "Figure 2. Agreement between platforms. A and B."]
    assert d.tables[0].cell(1, 1).text == "robust" and d.tables[0].cell(0, 0).paragraphs[0].runs[0].bold
    assert len(d.inline_shapes) == 2
    assert d.paragraphs[0].text == "Toy report" and d.paragraphs[1].text == "A. Author, B. Author"
    assert 'w:val="en-GB"' in d.styles.element.xml
    log = (tmp_path / "report_round1_draft_log.md").read_text(encoding="utf-8")
    assert "| c1\|Normal\|libraries | 47 | yes |" in log and "robust|x" in log
    assert any("robust|x" in w and "not covered" in w for w in draft.warnings)


@pytest.mark.parametrize("snippet, message", [
    ("{{nope}}", "unknown finding 'nope'"),
    ("{{bad|x}}", "failed the independent check"),
    ("{{c1|Normal|top_genus:.1f}}", "does not apply"),
    ("{{c1|Normal|libraries", "unbalanced"),
    ("![06 ONT]", "not in the figures index"),
    ("![11 ONT]", "was not written (no species rank"),
    ("{{na|x}}", "has no value (NA)"),
    ("{{c1|Normal|libraries:.1q}}", "bad format spec '.1q'"),
    ("![05 ONT #3]", "not in the figures index"),
])
def test_errors_write_nothing(tmp_path, snippet, message):
    src = make(tmp_path, body=f"# A\nText {snippet} here.\n" if not snippet.startswith("!") else f"# A\nText.\n\n{snippet}\n")
    with pytest.raises(DraftError) as e:
        build(src)
    assert any(message in p for p in e.value.problems)
    assert not (tmp_path / "report_round1.docx").exists()


def test_warnings(tmp_path):
    body = "# A\n\n![01 ONT]\n\n# B\nWe saw 12 genera and 3.5% in V3/V4 and 16S, see Figure 2 and figure 3. «…» and «…».\n"
    draft, out = build(make(tmp_path, body=body), check_only=True)
    assert out is None and not (tmp_path / "report_round1.docx").exists()
    w = "\n".join(draft.warnings)
    assert "heading 'A': no description paragraph" in w
    assert "number typed by hand (12, 3.5)" in w
    assert "2 placeholders «…» left" in w


def test_no_overwrite_and_cli(tmp_path, capsys):
    src = make(tmp_path)
    assert main([str(src)]) == 0
    assert "wrote" in capsys.readouterr().out
    assert main([str(src)]) == 2
    assert "never written over" in capsys.readouterr().err
    assert main([str(src), "--check"]) == 0
    assert main([str(tmp_path / "missing.md")]) == 2


def test_rounds_tool_edits_the_draft(tmp_path, capsys):
    src = make(tmp_path)
    _, out = build(src)
    (tmp_path / "new.png").write_bytes(tiny_png((0, 0, 255)))
    edits = tmp_path / "round2.yml"
    edits.write_text("author: Julio Test\ndate: 2026-10-14T12:00:00Z\nedits:\n"
                     "  - replace: {in: \"The Normal group has\", old: \"top genus\", new: \"most abundant genus\"}\n"
                     "  - figure: {caption: \"Figure 2.\", new: new.png}\n", encoding="utf-8")
    assert cli.main([out, str(edits), "--no-word"]) == 0
    printed = capsys.readouterr().out
    assert "reject-ours: pass" in printed and "author: pass" in printed
    assert (tmp_path / "report_round2.docx").exists()


def test_figure_parts_species_counts_and_bom(tmp_path):
    body = "# A\nCounts: {{dec|species}} species.\n\n![05 ONT]\n\n![05 ONT #2]\n"
    src = make(tmp_path, body=body)
    src.write_bytes(b"\xef\xbb\xbf" + src.read_bytes())                      # a BOM, as Notepad writes
    _, out = build(src)
    d = docx.Document(out)
    caps = [p.text for p in d.paragraphs if p.style.name == "Caption"]
    assert caps == ["Figure 1. ONT: Top genera.", "Figure 2. ONT: Top genera. Second part."]
    p = next(p for p in d.paragraphs if p.text.startswith("Counts"))
    assert [r.italic for r in p.runs if r.text == "4"] == [None]


@pytest.mark.parametrize("front, body, message", [
    ("title: Report {{nope}}\n", "# A\nText.\n", "title: unknown finding 'nope'"),
    ("title: T\nauthors: [\"{{bad|x}}\"]\n", "# A\nText.\n", "authors: finding 'bad|x' failed"),
    ("title: T\n", "# A\nText.\n\nTable: T\n| a | b |\n|---|---|\n| x | y |\na stray line\n", "does not start with '|'"),
])
def test_title_authors_and_tables_are_checked(tmp_path, front, body, message):
    with pytest.raises(DraftError) as e:
        build(make(tmp_path, body=body, front=front))
    assert any(message in p for p in e.value.problems)


def test_missing_image_and_existing_log(tmp_path):
    src = make(tmp_path)
    (tmp_path / "figures" / "12_cross_platform.png").unlink()
    with pytest.raises(DraftError) as e:
        build(src)
    assert any("image not found: 12_cross_platform.png" in p for p in e.value.problems)
    src = make(tmp_path)
    (tmp_path / "report_round1_draft_log.md").write_text("old", encoding="utf-8")
    with pytest.raises(DraftError):
        build(src)
    assert not (tmp_path / "report_round1.docx").exists()


@pytest.mark.parametrize("flag", [None, {}])
def test_findings_of_a_run_without_verification_are_reported_as_unchecked(tmp_path, flag):
    src = make(tmp_path, body="# A\nThere are {{c1|Normal|libraries}} libraries.\n")
    fs = [dict(f, verified=flag) for f in FINDINGS]      # {}: written by contamscope before 0.2.4
    (tmp_path / "findings.json").write_text(json.dumps(fs), encoding="utf-8")
    draft, _ = build(src, check_only=True)
    assert any("c1|Normal|libraries" in w and "not covered" in w for w in draft.warnings)
    assert draft.used["c1|Normal|libraries"][1] is None
