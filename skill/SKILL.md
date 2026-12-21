---
name: contamscope
description: Use when exploring taxonomy or assessing contaminants in low-biomass microbiome data (16S amplicon or shotgun) with negative controls, when setting up or running the contamscope R package, when writing findings from its outputs (robust_grid.csv, per_patient.csv, decontam_classes.csv, findings.json), when drafting the report, or when editing a taxonomy/contaminant report the user has already edited.
---

# contamscope

## Overview
contamscope (R package; repo `<repo>`, design in `docs/specs/`) runs the exploratory taxonomy and contaminant assessment that comes before formal statistics. Its numbers are verified; the risk is in **reading** them. Agreement between classifications is not robustness, and a larger share in the controls is not contamination.

## 1. Before running — ask, do not choose
These choices change every result. Put them to the user as one question with your recommendation, and wait for the answer before `cs_run` (unless the user has already stated them or said "use the defaults"):
1. Principal classification per platform (classifier + reference) and the sensitivity one.
2. Groups and their order (the first is the reference group); comparisons (e.g. outcome, matched Normal).
3. Filter: `min_reads_taxon`, `min_lib_reads`, `remove_genera`.
4. Decontam: method (`auto` uses DNA concentration when present), threshold, levels (genus/species), libraries.

Then: `cs_init()` → fill the config → `cs_check()` (fix every error it names) → `cs_run()`. Check `verify_log.txt`: report "N of M checks passed"; a failed check is a bug to fix before writing anything.

## 2. Writing a finding — the required template
Every finding you state (bullet, abstract, email, report) has all four parts, taken from the output files:
- **Claim** with the number (from `findings.json` or the CSV, never from memory).
- **Classifications:** the `robust_grid.csv` verdict.
- **Patients:** the `per_patient.csv` row for that statement — `holds_per_patient`, `top_patient`, `top_patient_share`.
- **Batch:** `batch_concentrated`, `top_batch` from the same row.

If `patient_clustered` or `batch_concentrated` is TRUE, the finding is written as that ("carried by one patient", "confined to batch B4"), not as a group difference — whatever the classification verdict says. `top`/`dominance` statements have no per-patient row; say so.

`per_patient.csv` columns (shares are 0–1, quote as %): `top_patient_share` = share of the signal from the top patient; `top_batch_signal_share` = share of the signal from the top batch; `top_batch_library_share` = that batch's share of the group's libraries (the comparison point, not a signal share).

Compact form for bullets and emails — one line per finding: *Claim + number (classifications; patients; batch)*, e.g. "*Haemophilus* >10% in 33% of High libraries — all 8 classifications, but one patient (P01, 90% of signal); not batch-bound."

## 3. Reading controls and decontam

| Output | Means | Does NOT mean |
|---|---|---|
| `sample-enriched` (≥ `enrichment_fold` × the control mean) | more abundant in the samples than in the controls | verified as real — it is a ratio, not a test |
| `control-dominant` (larger share in controls) | present in the controls; relative shares in low-input controls are inflated | contaminant — never remove on this alone |
| `shared` (above the control mean, below the fold) | the controls cannot separate it here | either a contaminant or enriched |
| `p_combined` < threshold | prevalence + DNA-concentration evidence of reagent DNA | — remove (the filter already did) |
| `rho_dna_conc` **negative** | share falls as DNA rises → reagent-like | — |
| `rho_dna_conc` **positive** | share rises with DNA → sample-like; argues *against* contamination | evidence for contamination |
| genus in controls but not flagged | keep; analyse with and without it (sensitivity) | silent removal |

The three classes are named for the samples, never the specimen type: `sample-enriched` means enriched in whatever the cohort's libraries are (breath, sputum, BAL, stool). Write it with the cohort's own word — "airway-enriched" for a breath-and-sputum cohort — and say which column it came from.

Two platforms disagreeing on the same specimens points to contamination first. Read richness only together with depth (`groups.csv` median_reads).

## 4. Writing style
Description directly under each heading; italic taxon names; British English unless told otherwise; paragraphs headed *Biological interpretation* in red and labelled exploratory; decisions left open as «…».

## 5. The first draft — use the package's tools, do not build your own
Never write a docx builder or type numbers into a report. The tools exist and check every number:
1. `cs_figures(project)` (if `figures/figures.csv` is missing), then `cs_draft_source(project, project$out_dir)` → `draft_source.md`.
2. Write the text **in `draft_source.md`**: fill each «…»; every number is a token `{{finding-id}}` or `{{id:.1f}}` naming a row of `findings.json` (settings are `config|…`; §2's patient and batch columns are `per_patient|<statement>|<classification>|top_patient_share` and so on); figures are `![05 ONT]`; red paragraphs start `*Biological interpretation.*`. Apply §2 to each finding.
3. `uv run --project <repo>/inst/report contamscope-draft draft_source.md --check` until it reports no errors; read every warning (typed number → make it a token).
4. Build without `--check` → `report_round1.docx` + `_draft_log.md`. Report: the path, findings used, warnings left.
Decisions the user has not taken stay «…»; list them in your reply.

## 6. Editing a report the user has edited
Never regenerate it, never edit its XML by hand: write the changes as a YAML edits file and run the rounds tool.
```
author: <the user's full name>        # ask once if unknown; never "Claude"
edits:
  - replace: {in: "<unique snippet of the paragraph>", old: "<text>", new: "<text>"}
  - paragraph_after: {anchor: "<snippet>", text: "<new paragraph>", colour: red}
```
`uv run --project <repo>/inst/report contamscope-round <latest>.docx edits.yml` writes the next `_roundN.docx` and its log; operations, matching rules and checks are in `inst/report/README.md`. Exit 0 = every check passed (reject-all gives the previous text, all revisions yours, Word opens it); otherwise fix the edits file and rerun — do not patch the output. The edit is exactly the requested content; offer anything further in your reply. Final pass: manuscript-review.

## Red flags — stop
- "Robust in all 8 classifications" with no per-patient or batch column quoted.
- "Probably a contaminant" from a share or a class label.
- Choosing a principal reference or threshold yourself "to save time" and calling it provisional.
- An edited .docx about to be regenerated, overwritten, or signed "Claude".
- A python-docx or XML script of your own for a contamscope report, or a number typed into report text.
