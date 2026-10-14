# Report part 3c: first docx draft

**Order within part 3:** 3a rounds → 3b figures → 3c first draft (this spec).

The draft is written as a plain-text source, reviewed and rewritten there, and built once into
`report_round1.docx`. After the user edits that file, only the rounds tool (3a) changes it.

## 1. Pieces

| Piece | Language | Does |
|---|---|---|
| `cs_draft_source(project, dir, figures = file.path(dir, "figures"), overwrite = FALSE)` | R | writes `draft_source.md`: the report skeleton with factual paragraphs, figures and «…» placeholders |
| `contamscope-draft <source.md> [--out path.docx] [--check]` | Python (`inst/report`) | resolves the numbers, builds the docx and a log |

`cs_draft_source` refuses to overwrite an existing source unless `overwrite = TRUE`, because the source is
edited by hand. `contamscope-draft` refuses to overwrite an existing docx (no override): a docx the user may have
edited is never regenerated.

## 2. Source format

```
---
title: Taxonomy and contaminant assessment
authors: [A. Author, B. Author]
findings: findings.json            # relative to the source
figures: figures/figures.csv       # cs_figures' index; images sit next to it
---
# Heading
A description paragraph. *Italic*, **bold**, and a number: {{ONT_x|High Grade|top_genus_pct:.1}}%.

![05 ONT]                          figure 05 for platform ONT (![12] for a project figure)

Table: Decisions taken so far
| Decision | Choice |
|---|---|
| Reference | «…» |

- a bullet

[red] A paragraph shown in red.
*Biological interpretation.* A paragraph starting like this is red without the marker.
<!-- notes to the writer; not in the docx -->
```

Blocks are separated by blank lines. Headings `#`–`###`; figures, tables and bullets as above.

## 3. Numbers

- `{{id}}` or `{{id:fmt}}` takes the value of finding `id` from `findings.json`; `fmt` is a Python format
  spec (`.1f`, `,d`, `.0%`). Defaults: integers `,` (104,565), other numbers one decimal, logicals yes/no, text
  as is. Values whose unit is `genus` or `species` are set in italics.
- **Errors (nothing written):** an unknown id, a finding whose independent check failed (`verified: false`),
  a figure missing from the index or not written, a bad format spec, unbalanced `{{`.
- **Warnings (in the log and on screen):** findings the independent check did not cover (`verified: null`),
  digits typed in prose (outside tokens, headings, and "Figure n"/"Table n"), «…» placeholders left, a
  heading not followed directly by a description paragraph.
- Run settings (top_n, enrichment_fold, high_load, fold_change, the filter minima, and each classification's
  decontam method and threshold) are findings too, with ids `config|...` and source `config`; they are inputs,
  so the log lists them as settings and they raise no "not covered" warning.
- Warnings are grouped per section and kind.
- `--check` reports errors and warnings without writing.

## 4. The docx

- Normal style Calibri 11 pt, British English (`en-GB`) as the document language.
- Figures numbered in order of appearance; caption paragraph (style Caption) below the image:
  "Figure n. Title. Caption." Tables likewise, caption above: "Table n. Text."
- Red is RGB FF0000, the same red the rounds tool uses.
- Output `report_round1.docx` next to the source (rounds then write `_round2`, ...), and
  `report_round1_draft_log.md` with every token used (id, value, verified), and all warnings.

## 5. The skeleton (`cs_draft_source`)

Section order follows the main spec §5. The principal platform is the first platform in config order; its
principal classification is its first classification. Numbers in the skeleton are tokens only.

- Title, authors (from `report: {title, authors}` in the config, else «…»).
- Abstract (question, what was done, findings, overall) and take-home messages: «…».
- Decisions: a table with «…» choices (reference, thresholds, decontam strategy, classification carried forward).
- Aim, with the reading note on red text.
- Data and methods: libraries per group; platforms, classifiers and references; contaminant assessment
  (method, threshold, genera flagged at that threshold); summary measures; verification.
- Principal platform: data quality (figures 01, 04, filter steps), composition (02, 03, 05, top genus per
  group), beneath the dominant (08), continuum (06, 07, core genera), comparisons (09, 10), classifier and
  reference (13).
- Complementary platform(s): the same composition paragraph and figures 05 and 11.
- Synthesis: figure 12; the robust-findings verdicts; the classification carried forward «…».
- Conclusions, decision log, references: «…». Supplementary: figures not placed above.

Figures that were skipped are left out with an HTML comment giving the reason.

## 6. Testing

- Python (toy findings and figures): values and formats; italic taxa; red paragraphs; figure and table
  numbering and captions; each error stops the build; warnings listed; `--check` writes nothing; no overwrite;
  the rounds tool applies a tracked replace and a figure swap to the draft and its checks pass.
- R: every token in the skeleton names an existing finding; every figure line names a written figure; labels
  come from the config; no overwrite.
- End to end on the toy project: `cs_write` + `cs_figures` + `cs_draft_source` + `contamscope-draft`.
- LUSC (local only): a draft from the 2026-10-13 run, rendered to PDF for review.
