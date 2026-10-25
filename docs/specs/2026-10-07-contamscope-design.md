# contamscope — design

**Date:** 2026-10-07
**Author:** Julio C. Ortega Cambara
**Origin:** the LUSC airway 16S taxonomy and contaminant exploration (the LUSC project folder, report v4 rounds 1–8).
This tool turns that work into something reusable on any project.

## 1. Purpose

contamscope is a reusable toolkit plus a Claude skill for the **exploratory taxonomy and contaminant assessment** of
low-biomass microbiome data. It runs before formal statistics and answers five questions:
- What do the negative controls contain?
- What does filtering remove?
- What does each sample group contain?
- What is shared along the groups?
- How much of the answer depends on the platform, classifier and reference?

The output is a set of verified tables and figures and a draft report. The report is then refined through
tracked-change rounds after the user has edited it.

**Success criteria**
1. A new project needs only a config file and the pipeline outputs to run the full exploration.
2. Re-running the LUSC data reproduces the 86 independently verified numbers of the LUSC report.
3. On the bundled toy dataset, the toolkit detects each planted artefact: a reagent contaminant, a patient-clustered
   signal and a batch artefact.
4. Every number in the report comes from `findings.json`, and the independent re-computation agrees with it.

**Out of scope:** running the bioinformatic pipelines; formal differential abundance, diversity statistics and
models (the downstream analysis); and any patient data inside the repo.

## 2. Form and location

- Standalone private GitHub repo `contamscope` at `<repo>`.
- An installable **R package** holds the engine, because decontam, vegan and the figure code are in R.
- **Python** tools handle the docx draft and the tracked-change rounds (python-docx, lxml).
- The **skill** is kept in the repo (`skill/SKILL.md`) and linked into `~/.claude/skills/contamscope/`.

```
contamscope/
  DESCRIPTION, NAMESPACE, R/          R package (engine, figures)
  inst/config/contamscope.yml         config template
  inst/extdata/toy/                   toy dataset with planted truths
  inst/report/                        docx template + Python round tools
  inst/verify/verify.py               independent re-computation
  tests/testthat/                     unit + toy-truth tests
  skill/SKILL.md, skill/reference/*   the skill and its reference files
  docs/specs/, docs/plans/
```

## 3. Sub-projects and build order

Each sub-project has its own plan, build and tests. They are built in this order:

1. **Core engine** (§4), including the toy dataset and tests.
2. **Skill, first version** (§6), written once the engine runs.
3. **Report** (§5): figures, findings and the docx draft, then the tracked-change rounds.
4. **Shotgun adapters** (§7).

Acceptance check after sub-project 1: run LUSC through contamscope and compare the result with the verified LUSC
numbers.

## 4. Core engine

### 4.1 Data model

There is one `cs_table` per classification:
- `counts`: features × libraries, integer;
- `lineage`: domain, phylum, class, order, family, genus, species;
- `meta`: the sample sheet;
- attributes: `id`, `platform`, `classifier`, `reference`.

A project (`cs_project`) is a named list of `cs_table` plus the parsed config.

**Standard sample sheet columns:**

| Column | Required | Notes |
|---|---|---|
| `sample_code` | yes | Joins the sample sheet to the counts. |
| `group` | yes | Ordered by the config. |
| `is_control` | yes | |
| `control_type` | no | |
| `patient` | no | Enables the per-patient checks. |
| `batch`, `run` | no | Enable the batch and run checks. |
| `dna_conc` | no | Enables decontam's combined method. |
| other clinical variables | no | |

### 4.2 Config (`contamscope.yml`)

```yaml
project: LUSC
sample_sheet: metadata.tsv
columns: {sample_code: sample_code, group: Histology_Grade, patient: patient_id, batch: Batch, run: run,
          is_control: is_control, control_type: Sample_Type, dna_conc: DNA_Conc}
groups: [Normal, Low Grade, High Grade, LUSC]
comparisons:                      # optional extra comparisons (e.g. outcome, matched Normal)
  - {id: prog_reg, column: Outcome, levels: [Progressive, Regressive], subset_group: High Grade}
  - {id: prog_matched_normal, column: Outcome, levels: [Progressive], matched_normal: true}
classifications:
  - {id: V3V4_dada2_eHOMD, platform: V3/V4, adapter: ampliseq_dada2, path: V3V4/Reports/dada_HOMD_v3v4,
     classifier: DADA2, reference: eHOMD}
filter: {min_reads_taxon: 10, min_lib_reads: 70, remove_genera: [Bradyrhizobium],
         decontam: {method: auto, threshold: 0.1, levels: [genus], libraries: groups}}
enrichment_fold: 5
top_n: 10
out_dir: results/contamscope
```

`decontam.method: auto` chooses the method from the data: `combined` when at least 3 non-control libraries scored
by decontam have a positive `dna_conc`, otherwise `prevalence`. `levels` lists the ranks decontam scores and removes: `genus` and/or `species` (any other level stops `cs_config`). `libraries: groups` scores the grouped sample libraries and the controls; `libraries: all` scores every
library of the output that is in the sample sheet. A comparison entry takes only `id`, `column`, `levels`,
`subset_group` and `matched_normal`; any other key stops `cs_config`.

### 4.3 Functions

The functions run in this order:

| Step | Function | Output |
|---|---|---|
| Template | `cs_init(dir)` | Writes the config template. |
| Read | `cs_read(config)` | Runs the adapters and returns a `cs_project`. Output libraries absent from the sheet are ignored and noted, as are sheet libraries absent from an output and group values that are neither groups nor controls; it stops only when no library of an output matches the sheet. |
| Validate | `cs_check(project)` | Stops on a missing group or control, an empty lineage or one without any genus, a precomputed decontam method without a decontaminated table, and a comparison column, `subset_group`, variable or site column that does not exist (naming it and the sheet). Empty or HTML taxonomy files stop at `cs_read`. Warns when an optional field is missing. |
| Filter | `cs_filter(project)` | Filtered tables plus the reads removed at each step (non-bacterial/unassigned, taxon below the read minimum, removed genera, decontam, libraries below depth, retained). Retained counts only the analysis libraries; the reads of sample libraries below `min_lib_reads` are the 'libraries below depth' step. The steps must add up to 100% of sample reads. |
| Controls | `cs_decontam(project)` | Scores exactly what the filter scored (the table after the read minimum and removed genera, on the decontam libraries, at each configured level) with the method the filter applied plus prevalence for comparison (with `precomputed` or `none`, prevalence and, when the data allow it, combined); the threshold table (0.01 / 0.1 / 0.5: features flagged and the share of sample reads they carry); sample:control ratio classes (sample-enriched ≥ fold, shared, control-dominant); correlation of each taxon with DNA concentration. |
| Composition | `cs_summary(project)` | Top-N per group; core (present in every group) ranked by abundance × prevalence; beneath-the-dominant layer (ranks N+1 to 2N) with sample-enrichment flags; balanced resampling of the top-N share; genus sets for the intersections; comparison sets. |
| Robustness | `cs_robust(project)` | A findings × classifications grid (holds / does not hold); median Bray–Curtis agreement of the same library between classifications; cross-platform pairs (shared genera, Spearman ρ over genera detected on both, paired versus unpaired Bray–Curtis). |
| Confounding | `cs_confound(project)` | Single-variable PERMANOVA R² for each variable; a per-patient re-check of every library-level finding (patients with ≥ 1 library meeting the condition); for each signal, the share of it in one batch and in one patient; a proximal/distal gradient when a site column is given. |
| Verify | `cs_verify(project, dir)` | Calls `inst/verify/verify.py` on the output folder `dir`. From the raw tables, with separate code, it recomputes per classification and group the libraries, genera, median reads, top genus and its abundance, the core, the genera shared by all groups but the last, the high-load shares, and every read-accounting step (and that the steps add up to 100%). It does not recompute decontam scores, the robustness verdicts or the per-patient checks; it takes decontam's removals as given. Returns a pass/fail table and records the outcome in `run_log.txt`. |
| All | `cs_run(config)` | Runs every step and writes the outputs. |

**Adapters (sub-project 1):**
- `generic_tsv`: counts plus a lineage table;
- `biom`;
- `ampliseq_dada2`: ASV table plus the DADA2 taxonomy. Kingdom-only ASVs are counted as unassigned. Either the
  `Species` or the `Species_exact` column is accepted;
- `ampliseq_kraken2`: ASV taxonomy; when rank columns are empty, the lineage is recovered from the Kraken2 report
  hierarchy;
- `wf16s`: the abundance table as output.

### 4.4 Outputs

All outputs go to one folder per run, `out_dir/<date>_<project>/`:
- CSVs for each step;
- `findings.json`. Each entry has `id`, `value`, `unit`, `classification`, `group`, `source` (the function and the
  CSV) and `verified` (true/false). Figures and the report read only from this file;
- `run_log.txt`, holding the config hash, package versions, any warnings and notes, and the verification outcome.

### 4.5 Error handling

- Validation stops early, with a plain message that names the file, the column or the sample.
- A missing optional field skips its check. The warning is logged and also appears in the report's limitations
  section.
- A classification whose output is missing is shown as "pending", not as an error.

### 4.6 Testing

- **Unit tests (testthat)** for each function.
- **Toy dataset with planted truths.** Two platforms, two classifiers and two references (eight classifications);
  four groups; controls; patients; batches; DNA concentration. Planted are:
  - (a) a reagent contaminant whose share falls as DNA concentration rises, which must be flagged;
  - (b) a genus that dominates the controls but is sample-like, which must not be flagged by the combined method;
  - (c) a signal carried by one patient, which must be marked patient-clustered;
  - (d) a signal confined to one batch, which must be marked batch-concentrated;
  - (e) a taxonomy file that is empty or HTML, which `cs_read` must stop on.
- **Independent verification:** `verify.py` must agree with the engine on the toy dataset.
- **Acceptance:** the LUSC run reproduces the 86 verified LUSC numbers.

## 5. Report (sub-project 3)

**Figures** (`cs_report_figures()`):
- 2×2 panels (A–D), one per classification of a platform, in a fixed order;
- one shared legend and centred titles;
- one colour per taxon across every figure, from a project palette.

The standard figures are:
- rarefaction;
- control composition (x-axis: control code with its reads; control sources in the caption);
- control and sample prevalence;
- reads removed by the filter;
- top-N per group and the continuum stream;
- beneath-the-dominant genera (sample-enriched genera in bold);
- intersections and UpSet;
- core heatmap (full group names);
- comparison panels;
- species within genus (for long reads);
- cross-platform plots;
- the reference-specific read share.

**Findings and text:** every number in the text comes from `findings.json`. Decision placeholders are written «…».

**First draft** (`cs_report_docx()`, Python). The template's structure is:
- title and authors;
- abstract (question, what was done, findings, overall) and take-home messages;
- decisions;
- aim, with a reading note on the red text;
- data and methods (cohort, sequencing, references, contaminant assessment, summary measures with formulas, other
  variables, verification);
- principal platform: data quality, composition, beneath-the-dominant, continuum, comparisons, classifier and
  reference;
- complementary platform: what it adds;
- synthesis: references, platforms, robust findings, the classification carried forward;
- conclusions and decision log;
- references;
- supplementary material.

Writing rules: a description directly under each heading; italic taxon names; British English by default;
*Biological interpretation* paragraphs in red.

**Rounds** (`inst/report/rounds/`, Python): once the user has edited the docx it is never regenerated. The tools are:
- tracked insert, replace (across runs and inside earlier insertions, using a nested `w:del`), delete a paragraph,
  recolour (`w:rPrChange`), insert a cell, swap a figure by MD5;
- author set from the config (the user's name);
- each round writes a new versioned file;
- validation: the reject-all view must equal the previous version, every revision must carry the configured author,
  and Word must be able to open the file.

## 6. Skill (sub-project 2)

`skill/SKILL.md`, about 500 words, with longer material in `skill/reference/`.

- **Triggers:** a request to explore taxonomy or contaminants, to run a contaminant assessment, or a new amplicon or
  shotgun dataset with negative controls.
- **Workflow:**
  1. `cs_init` and fill the config with the user;
  2. `cs_check`;
  3. `cs_run`;
  4. review the findings with the user before writing;
  5. draft the report;
  6. the user edits it;
  7. tracked rounds;
  8. final pass with manuscript-review;
  9. a short collaborator email, kept local.
- **Judgement rules, each learned on LUSC:**
  - presence in a control is not contamination; use enrichment over the controls and the combined test;
  - a share of reads is not an amount of DNA;
  - re-check every robust finding per patient and per batch before stating it;
  - when two platforms disagree on the same specimen, check for contamination first;
  - read richness only together with depth;
  - a signal concentrated in one batch is technical until shown otherwise.
- **Stop and ask the user about:** the reference, the thresholds, the decontam strategy, the classification carried
  forward, and anything the metadata cannot answer (sampling method, procedural controls).
- **Docx rules:** tracked changes only, under the user's name; versioned files; never overwrite a file the user has
  open or has edited.
- **Data safety:** results, metadata and docx files never go into a git repo, and patient codes stay out of shared
  text unless needed.
- **Skill testing** follows writing-skills: a baseline run on the toy dataset without the skill, then with it.

## 7. Shotgun adapters (sub-project 4)

- nf-core/taxprofiler: one adapter per profiler output;
- Kraken2/Bracken reports;
- MetaPhlAn tables.

They use relative abundance (or estimated reads where the profiler gives them). Host and unclassified reads are
reported as filter steps. The same decontam rules apply, with the frequency method only when DNA concentration is
given.

## 8. Risks

| Risk | Mitigation |
|---|---|
| Adapters break when a pipeline changes its output format. | Pin the supported versions in the adapter docs, test against fixtures, and fail clearly when a format is not recognised. |
| The report template is too LUSC-specific. | Sections are driven by the config; sections without data (for example a single platform) are dropped. |
| Users read "robust" without per-patient checks. | `cs_confound` runs by default whenever a patient column exists, and the report states the per-patient result next to every robust finding. |
