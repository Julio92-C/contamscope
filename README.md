<h1 align="center">🔬 contamscope</h1>

<p align="center">
  <b><i>Exploratory taxonomy and contaminant assessment for low-biomass microbiome data</i></b><br/>
  From 16S amplicon or shotgun classifier outputs and their negative controls to verified tables, report figures,
  a first report draft and tracked-change revision rounds, with every number checked independently.
</p>

<p align="center">
  <img alt="R" src="https://img.shields.io/badge/R-%E2%89%A5%204.3-276DC3?logo=r&logoColor=white">
  <img alt="Python" src="https://img.shields.io/badge/Python-%E2%89%A5%203.10-3776AB?logo=python&logoColor=white">
  <img alt="Data" src="https://img.shields.io/badge/data-16S%20amplicon%20%7C%20shotgun-2E8B57">
  <img alt="Platform" src="https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-lightgrey">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-blue">
  <img alt="Status" src="https://img.shields.io/badge/status-alpha-orange">
</p>

---

## ✨ Why this exists

In low-biomass samples (lung tissue, bronchoalveolar lavage, blood, placenta) a large share of the reads can come
from reagents and the laboratory rather than the sample. Before any formal statistics, an exploratory assessment
has to answer: what is in the samples, what is in the negative controls, what should be removed, and which
findings survive a change of classifier, reference database, sequencing platform, patient or batch?

Done by hand, that assessment means dozens of scripts per project, numbers copied into a Word file, and figures
that drift out of step with the tables. **contamscope** does it from one `contamscope.yml` per project. Every
number in its tables, figures and report draft is recomputed by an independent script, and every finding is
re-checked across classifications, patients and batches before it is written.

---

## 🗺️ How it works

```mermaid
flowchart TD
    subgraph IN["Inputs"]
        A1["16S amplicon<br/>nf-core/ampliseq · EPI2ME wf-16s<br/>BIOM · generic TSV"]
        A2["Shotgun<br/>Kraken2 / Bracken · taxprofiler (taxpasta)<br/>MetaPhlAn"]
        A3["Sample sheet<br/>groups · controls · patient · batch · DNA concentration"]
        A4["contamscope.yml<br/>one per project"]
    end

    subgraph ENGINE["Engine (R): cs_run"]
        B1["cs_read: adapters → one table format"]
        B2["cs_check: sample sheet and outputs"]
        B3["cs_filter: non-bacterial, host, read minimum, removed genera"]
        B4["cs_decontam: prevalence or combined with DNA concentration"]
        B5["cs_summary: groups, top genera, beneath the dominant, core, intersections"]
        B6["cs_robust: findings across classifiers, references, platforms"]
        B7["cs_confound: per patient, per batch, variance explained"]
    end

    V["verify.py: independent recomputation<br/>→ findings.json (verified)"]

    subgraph REPORT["Report"]
        C1["cs_figures: 13 figures + plotted data<br/>(own check)"]
        C2["cs_draft_source → draft_source.md<br/>numbers as finding tokens"]
        C3["contamscope-draft → report_round1.docx"]
        C4["contamscope-round: tracked changes<br/>on the edited report → _round2, _round3 …"]
    end

    S["🤖 Claude skill (skill/SKILL.md)<br/>runs the steps, asks before choices,<br/>reads controls and findings safely"]

    A1 & A2 --> B1
    A3 & A4 --> B1
    B1 --> B2 --> B3 --> B4 --> B5 --> B6 --> B7 --> V
    V --> C1 --> C2 --> C3 --> C4
    S -. guides .-> ENGINE
    S -. guides .-> REPORT
```

---

## 🚀 Features

- 🧾 **One config per project.** Groups, controls, classifications, thresholds and the words used in figures
  (e.g. `sample: BAL`, `control: blank`) live in `contamscope.yml`. The code never changes.
- 🔌 **Many pipelines, one format.** Adapters for nf-core/ampliseq (DADA2 and Kraken2), EPI2ME wf-16s, BIOM,
  generic TSV, Kraken2/Bracken reports, nf-core/taxprofiler (taxpasta) and MetaPhlAn.
- 🧪 **Controls read correctly.** decontam prevalence, or combined with DNA concentration when it is given; a
  genus that merely dominates the controls is not called a contaminant.
- 🧮 **Read accounting.** Every read removed is attributed to a filter step (unclassified, host, other
  non-bacterial, read minimum, removed genera, decontam, libraries below depth); the steps add up to 100%.
- 🛡️ **Robustness before claims.** Each finding is tested in every classification, then per patient and per
  batch, so a signal carried by one patient or one batch is reported as that.
- ✅ **Independent verification.** A separate Python script recomputes the tables from the raw counts; figures
  are re-checked against their plotted data; the report draft refuses numbers that are not verified findings.
- 📊 **Report figures.** 13 standard figures, 2×2 panels per platform, one colour per taxon across the project.
- 📝 **Report draft and revision rounds.** A first `.docx` built from a text source in which every number is a
  token, then tracked-change rounds under your name on the version you have edited, never a regenerated file.
- 🤖 **Claude skill.** `skill/SKILL.md` tells Claude how to run the package, when to stop and ask, and how to
  state findings with their patient and batch checks.

---

## 📦 Install

```r
install.packages(c("yaml", "jsonlite", "vegan", "ggplot2", "patchwork")); BiocManager::install("decontam")
# from the repo folder:
install.packages(".", repos = NULL, type = "source")
```

The verification, the report draft and the rounds use Python through [uv](https://docs.astral.sh/uv/)
(`inst/report`, `inst/verify`); no other setup is needed.

---

## ⚡ Quick start

```r
library(contamscope)
cs_init("my_project")                     # writes my_project/contamscope.yml; fill it in
p <- cs_run("my_project/contamscope.yml")  # tables + findings.json + verification in out_dir
cs_figures(p)                              # figures/ with plotted data and figures.csv
cs_draft_source(p, p$out_dir)              # draft_source.md: write the text here
```

```bash
uv run --project inst/report contamscope-draft <out_dir>/draft_source.md --check   # until no errors
uv run --project inst/report contamscope-draft <out_dir>/draft_source.md           # report_round1.docx
uv run --project inst/report contamscope-round report_round1.docx edits.yml        # after you edit it
```

To try it on the bundled synthetic data:
`cs_run(system.file("extdata", "toy", "contamscope.yml", package = "contamscope"), out_dir = tempdir())`

---

## 🔌 Inputs

| `adapter:` | Input |
|---|---|
| `ampliseq_dada2`, `ampliseq_kraken2` | nf-core/ampliseq results folder (ASV table + taxonomy; `decontaminated: true` reads its decontam output) |
| `wf16s` | EPI2ME wf-16s `abundance_table_species.tsv` or its run folder |
| `biom` | BIOM 1.0 (JSON) |
| `generic_tsv` | counts with a `taxonomy` column, rank columns, or a separate `lineage:` table |
| `kraken2` | a folder of per-sample Kraken2 reports or Bracken reports (`bracken -w`); `pattern:` and `sample_regex:` pick the files and the library code |
| `taxpasta` | nf-core/taxprofiler's merged taxpasta table, made with `--add-lineage --add-rank-lineage` (and `--add-rank` for MetaPhlAn/mOTUs); `profiler:` names the profiler |
| `metaphlan` | a merged MetaPhlAn 3/4 table, or a folder of profiles (`-t rel_ab_w_read_stats` gives estimated reads) |

taxprofiler names Kraken2 reports `<sample>_<db>.kraken2.kraken2.report.txt`; take the library code with
`sample_regex: "^(.+)_<db>\\."` (the first group is the code). For shotgun data, unclassified, host (phylum
Chordata) and other non-bacterial reads are separate filter steps. Relative abundances are scaled to parts per
million: the read thresholds then apply to parts per million and rarefaction is skipped.

---

## 📤 Outputs

| File | Contents |
|---|---|
| `filter_steps.csv` | reads removed at each step, per classification |
| `decontam_*.csv` | decontam scores, flags, classes and threshold sweep |
| `groups.csv`, `top_genera.csv`, `beneath.csv`, `core.csv`, `intersections.csv` | composition per group |
| `robust_grid.csv`, `agreement.csv`, `cross_platform.csv` | findings across classifications and platforms |
| `per_patient.csv`, `variance_explained.csv` | patient and batch checks |
| `findings.json` | every reportable number, with its source and whether the independent check passed |
| `figures/` | PNGs, `_data.csv` per figure, `palette.csv`, `figures.csv` |
| `run_log.txt`, `verify_log.txt` | versions, notes, verification result |

### Figures

`cs_figures(p)` draws, per platform: 01 rarefaction, 02 control composition, 03 control vs sample prevalence,
04 reads removed, 05 top genera per group, 06 continuum stream, 07 core heatmap (stage 1); 08 beneath the
dominant, 09 UpSet, 10 comparison sets, 11 species within genus, 12 cross-platform agreement (one per project),
13 reference share (stage 2). A figure whose condition fails is listed in `figures.csv` as skipped, with the
reason. Optional config keys: `labels`, `palette` (pinned taxon colours), `group_colours`.

### Report

`cs_draft_source()` writes the report skeleton with every number a `{{finding}}` token, figures placed, and «…»
where text or a decision is still needed. `contamscope-draft` refuses unknown or failed findings and undrawn
figures, and warns about numbers typed by hand. Once you have edited the `.docx`, changes go through
`contamscope-round` as tracked changes under your name, in a new versioned file, with reject-all and Word checks.
Details: [`inst/report/README.md`](inst/report/README.md).

---

## 🤖 Claude skill

[`skill/SKILL.md`](skill/SKILL.md) is a short instruction file for Claude (Claude Code). It is not code: it tells
Claude which package functions to run and in what order, which choices to put to you before running (reference,
thresholds, decontam strategy), how to read controls and decontam output, how to state a finding with its
classification, patient and batch checks, and to draft and revise reports only through the tools above. Link
it into `~/.claude/skills/contamscope` to use it. Its test record is in [`skill/TESTING.md`](skill/TESTING.md).

---

## 📚 Design documents

- Overall design: [`docs/specs/2026-10-07-contamscope-design.md`](docs/specs/2026-10-07-contamscope-design.md)
- Figures: [`docs/specs/2026-10-12-report-figures-design.md`](docs/specs/2026-10-12-report-figures-design.md)
- Report draft: [`docs/specs/2026-10-14-report-draft-design.md`](docs/specs/2026-10-14-report-draft-design.md)
- Shotgun adapters: [`docs/specs/2026-10-14-shotgun-adapters-design.md`](docs/specs/2026-10-14-shotgun-adapters-design.md)

Key methods: Davis, N. M. *et al.* (2018). *Simple statistical identification and removal of contaminant
sequences in marker-gene and metagenomics data.* **Microbiome**, 6, 226 (decontam). Oksanen, J. *et al.*
**vegan: Community Ecology Package** (R package).

---

## 📬 Contact

👤 **Julio C. Ortega Cambara**

🎓 PhD Candidate — Computational Bioinformatics

🏛️ School of Biomedical Sciences, University of West London

📍 St Mary's Rd, London W5 5RF

✉️ Email: [32104617@student.uwl.ac.uk](mailto:32104617@student.uwl.ac.uk)

---

## 📜 License

MIT — see [`LICENSE`](LICENSE).

---

<p align="center">
  Made with ☕, 🧬, and a lot of negative controls.
</p>
