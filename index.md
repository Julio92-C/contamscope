# 🔬 contamscope

***Exploratory taxonomy and contaminant assessment for low-biomass
microbiome data***  
From 16S amplicon or shotgun classifier outputs and their negative
controls to verified tables, report figures, a first report draft and
tracked-change revision rounds, with every number checked independently.

![R](https://img.shields.io/badge/R-%E2%89%A5%204.3-276DC3?logo=r&logoColor=white)![Python](https://img.shields.io/badge/Python-%E2%89%A5%203.10-3776AB?logo=python&logoColor=white)![Data](https://img.shields.io/badge/data-16S%20amplicon%20%7C%20shotgun-2E8B57)![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-lightgrey)![License](https://img.shields.io/badge/license-MIT-blue)![Status](https://img.shields.io/badge/status-alpha-orange)[![DOI](https://img.shields.io/badge/DOI-10.5281%2Fzenodo.25904986-blue)](https://doi.org/10.5281/zenodo.25904986)

[Website](https://julio92-c.github.io/contamscope/) · [How-to
guides](https://julio92-c.github.io/contamscope/articles/) · [Function
reference](https://julio92-c.github.io/contamscope/reference/) ·
[Wiki](https://github.com/Julio92-C/contamscope/wiki)

------------------------------------------------------------------------

## ✨ Why this exists

In low-biomass samples (lung tissue, bronchoalveolar lavage, blood,
placenta) a large share of the reads can come from reagents and the
laboratory rather than the sample. Before any formal statistics, an
exploratory assessment has to answer: what is in the samples, what is in
the negative controls, what should be removed, and which findings
survive a change of classifier, reference database, sequencing platform,
patient or batch?

Done by hand, that assessment means dozens of scripts per project,
numbers copied into a Word file, and figures that drift out of step with
the tables. **contamscope** does it from one `contamscope.yml` per
project. Every number in its tables, figures and report draft is
recomputed by an independent script, and every finding is re-checked
across classifications, patients and batches before it is written.

------------------------------------------------------------------------

## 🗺️ How it works

``` mermaid
flowchart LR
    S["🤖 Claude skill<br/>runs the steps,<br/>asks before choices"]

    subgraph IN["📥 Inputs"]
        direction TB
        A1["16S amplicon · shotgun<br/>classifier outputs"]
        A2["sample sheet<br/>+ contamscope.yml"]
    end

    subgraph ENGINE["⚙️ Engine (R) · cs_run"]
        direction TB
        B1["read · check · filter"] --> B2["decontam · summary"] --> B3["robustness · patient<br/>and batch checks"]
    end

    subgraph CHECK["✅ Verification"]
        direction TB
        V1["independent<br/>recomputation"] --> V2["findings.json"]
    end

    subgraph REPORT["📝 Report"]
        direction TB
        C1["13 figures"] --> C2["draft → .docx"] --> C3["tracked-change<br/>rounds"]
    end

    IN --> ENGINE --> CHECK --> REPORT
    S -. guides .-> ENGINE
    S -. guides .-> REPORT
```

------------------------------------------------------------------------

## 🚀 Features

- 🧾 **One config per project.** Groups, controls, classifications,
  thresholds and the words used in figures (e.g. `sample: BAL`,
  `control: blank`) live in `contamscope.yml`. The code never changes.
- 🔌 **Many pipelines, one format.** Adapters for nf-core/ampliseq
  (DADA2 and Kraken2), EPI2ME wf-16s, BIOM, generic TSV, Kraken2/Bracken
  reports, nf-core/taxprofiler (taxpasta) and MetaPhlAn.
- 🧪 **Controls read correctly.** decontam prevalence, or combined with
  DNA concentration when it is given; a genus that merely dominates the
  controls is not called a contaminant.
- 🧮 **Read accounting.** Every read removed is attributed to a filter
  step (unclassified, host, other non-bacterial, read minimum, removed
  genera, decontam, libraries below depth); the steps add up to 100%.
- 🛡️ **Robustness before claims.** Each finding is tested in every
  classification, then per patient and per batch, so a signal carried by
  one patient or one batch is reported as that.
- ✅ **Independent verification.** A separate Python script recomputes
  the tables from the raw counts; figures are re-checked against their
  plotted data; the report draft refuses findings that failed the check
  and warns about those it did not cover.
- 📊 **Report figures.** 13 standard figures, 2×2 panels per platform,
  one colour per taxon across the project.
- 📝 **Report draft and revision rounds.** A first `.docx` built from a
  text source in which every number is a token, then tracked-change
  rounds under your name on the version you have edited, never a
  regenerated file.
- 🤖 **Claude skill.** `skill/SKILL.md` tells Claude how to run the
  package, when to stop and ask, and how to state findings with their
  patient and batch checks.

------------------------------------------------------------------------

## 📦 Install

``` r

# the current version, ready built from r-universe (decontam comes from Bioconductor, so its repositories are listed too)
# if BiocManager is missing: install.packages("BiocManager")
install.packages("contamscope",
  repos = c("https://julio92-c.r-universe.dev", BiocManager::repositories()))

# or a fixed version from GitHub (replace v0.2.6 with the tag you want from the Releases page):
options(repos = BiocManager::repositories())
remotes::install_github("Julio92-C/contamscope@v0.2.6")

# or from a downloaded release tarball (Releases page) or a clone of the repo:
install.packages(c("yaml", "jsonlite", "vegan", "ggplot2", "patchwork")); BiocManager::install("decontam")
install.packages("contamscope_0.2.6.tar.gz", repos = NULL, type = "source")   # or "." from the repo folder
```

The optional SCRuB step needs
`remotes::install_github("Shenhav-and-Korem-labs/SCRuB")`. Changes
between versions are in
[NEWS.md](https://julio92-c.github.io/contamscope/NEWS.md).

The verification, the report draft and the rounds use Python through
[uv](https://docs.astral.sh/uv/) (`inst/report`, `inst/verify`); no
other setup is needed. The verification can also use a Python with
pandas (`verify: {python: ...}`). If neither is found it is skipped with
a warning; `verify: {required: true}` stops the run instead.

### 🐳 Docker

Everything in one image (R, contamscope, decontam, SCRuB, uv, the report
tools):

``` R
docker run --rm -v "$PWD:/work" ghcr.io/julio92-c/contamscope:0.2.6 \
  Rscript -e 'contamscope::cs_run("contamscope.yml")'
```

Paths in `contamscope.yml` are relative to the folder you mount at
`/work`.

The report tools are on the path inside the container, for example
`docker run --rm -v "$PWD:/work" ghcr.io/julio92-c/contamscope:0.2.6 contamscope-draft <out_dir>/draft_source.md --check`
(drop `--check` to write `report_round1.docx`), and
`contamscope-round report_round1.docx edits.yml` after your edits.

In PowerShell, mount with `-v ${PWD}:/work` and double the single quotes
inside the R expression:
`Rscript -e 'contamscope::cs_run(''contamscope.yml'')'`.

------------------------------------------------------------------------

## ⚡ Quick start

``` r

library(contamscope)
cs_init("my_project")                     # writes my_project/contamscope.yml; fill it in
p <- cs_run("my_project/contamscope.yml")  # tables + findings.json + verification in out_dir
cs_figures(p)                              # figures/ with plotted data and figures.csv
cs_draft_source(p, p$out_dir)              # draft_source.md: write the text here
```

``` bash
uv run --project inst/report contamscope-draft <out_dir>/draft_source.md --check   # until no errors
uv run --project inst/report contamscope-draft <out_dir>/draft_source.md           # report_round1.docx
uv run --project inst/report contamscope-round report_round1.docx edits.yml        # after you edit it
```

To try it on the bundled synthetic data:
`cs_run(system.file("extdata", "toy", "contamscope.yml", package = "contamscope"), out_dir = tempdir())`

------------------------------------------------------------------------

## 🔌 Inputs

| `adapter:` | Input |
|----|----|
| `ampliseq_dada2`, `ampliseq_kraken2` | nf-core/ampliseq results folder (ASV table + taxonomy; `decontaminated: true` reads its decontam output) |
| `wf16s` | EPI2ME wf-16s `abundance_table_species.tsv` or its run folder |
| `biom` | BIOM 1.0 (JSON) |
| `generic_tsv` | counts with a `taxonomy` column, rank columns, or a separate `lineage:` table |
| `kraken2` | a folder of per-sample Kraken2 reports or Bracken reports (`bracken -w`); `pattern:` and `sample_regex:` pick the files and the library code |
| `taxpasta` | nf-core/taxprofiler’s merged taxpasta table, made with `--add-lineage --add-rank-lineage` (and `--add-rank` for MetaPhlAn/mOTUs); `profiler:` names the profiler |
| `metaphlan` | a merged MetaPhlAn 3/4 table, or a folder of profiles (`-t rel_ab_w_read_stats` gives estimated reads) |

taxprofiler names Kraken2 reports
`<sample>_<db>.kraken2.kraken2.report.txt`; take the library code with
`sample_regex: "^(.+)_<db>\\."` (the first group is the code). For
shotgun data, unclassified, host (phylum Chordata) and other
non-bacterial reads are separate filter steps. Relative abundances are
scaled to parts per million: the read thresholds then apply to parts per
million and rarefaction is skipped.

------------------------------------------------------------------------

## 📤 Outputs

| File | Contents |
|----|----|
| `filter_steps.csv` | reads removed at each step, per classification |
| `decontam_*.csv` | decontam scores, flags, classes and threshold sweep |
| `groups.csv`, `top_genera.csv`, `beneath.csv`, `core.csv`, `intersections.csv` | composition per group |
| `robust_grid.csv`, `agreement.csv`, `cross_platform.csv` | findings across classifications and platforms |
| `per_patient.csv`, `variance_explained.csv` | patient and batch checks |
| `findings.json` | every reportable number, with its source and whether the independent check passed |
| `figures/` | PNGs, `_data.csv` per figure, `palette.csv`, `figures.csv` |
| `run_log.txt`, `verify_log.txt` | versions, notes, verification result |

### Figures

`cs_figures(p)` draws, per platform: 01 rarefaction, 02 control
composition, 03 control vs sample prevalence, 04 reads removed, 05 top
genera per group, 06 continuum stream, 07 core heatmap (stage 1); 08
beneath the dominant, 09 UpSet, 10 comparison sets, 11 species within
genus, 12 cross-platform agreement (one per project), 13 reference share
(stage 2). A figure whose condition fails is listed in `figures.csv` as
skipped, with the reason. Optional config keys: `labels`, `palette`
(pinned taxon colours), `group_colours`.

### Report

[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)
writes the report skeleton with every number a `{{finding}}` token,
figures placed, and «…» where text or a decision is still needed.
`contamscope-draft` refuses unknown or failed findings and undrawn
figures, and warns about numbers typed by hand. Once you have edited the
`.docx`, changes go through `contamscope-round` as tracked changes under
your name, in a new versioned file, with reject-all and Word checks.
Details:
[`inst/report/README.md`](https://julio92-c.github.io/contamscope/inst/report/README.md).

------------------------------------------------------------------------

## 🤖 Claude skill

[`skill/SKILL.md`](https://julio92-c.github.io/contamscope/skill/SKILL.md)
is a short instruction file for Claude (Claude Code). It is not code: it
tells Claude which package functions to run and in what order, which
choices to put to you before running (reference, thresholds, decontam
strategy), how to read controls and decontam output, how to state a
finding with its classification, patient and batch checks, and to draft
and revise reports only through the tools above. Link it into
`~/.claude/skills/contamscope` to use it. Its test record is in
[`skill/TESTING.md`](https://julio92-c.github.io/contamscope/skill/TESTING.md).

------------------------------------------------------------------------

## 📚 Design documents

- Overall design:
  [`docs/specs/2026-10-07-contamscope-design.md`](https://julio92-c.github.io/contamscope/docs/specs/2026-10-07-contamscope-design.md)
- Figures:
  [`docs/specs/2026-10-12-report-figures-design.md`](https://julio92-c.github.io/contamscope/docs/specs/2026-10-12-report-figures-design.md)
- Report draft:
  [`docs/specs/2026-10-14-report-draft-design.md`](https://julio92-c.github.io/contamscope/docs/specs/2026-10-14-report-draft-design.md)
- Shotgun adapters:
  [`docs/specs/2026-10-14-shotgun-adapters-design.md`](https://julio92-c.github.io/contamscope/docs/specs/2026-10-14-shotgun-adapters-design.md)

Key methods: Davis, N. M. *et al.* (2018). *Simple statistical
identification and removal of contaminant sequences in marker-gene and
metagenomics data.* **Microbiome**, 6, 226 (decontam). Oksanen, J. *et
al.* **vegan: Community Ecology Package** (R package).

------------------------------------------------------------------------

## 📖 Citation

Ortega Cambara, J. C. (2027). *contamscope: Exploratory Taxonomy and
Contaminant Assessment for Low-Biomass Microbiome Data* (R package,
version 0.2.6). Zenodo. <https://doi.org/10.5281/zenodo.25904987>

That DOI is for version 0.2.6. <https://doi.org/10.5281/zenodo.25904986>
stands for all versions and leads to the latest. Cite the DOI of the
version you ran (listed on Zenodo, from 0.2.6 on). In R,
`citation("contamscope")` names the version you have installed. Cite
decontam too, which does the contaminant test.

------------------------------------------------------------------------

## 📬 Contact

👤 **Julio C. Ortega Cambara**

🎓 PhD Candidate — Computational Bioinformatics

🏛️ School of Biomedical Sciences, University of West London

📍 St Mary’s Rd, London W5 5RF

🆔 ORCID: [0009-0008-5244-1373](https://orcid.org/0009-0008-5244-1373)

✉️ Email: <32104617@student.uwl.ac.uk>

------------------------------------------------------------------------

## 📜 License

MIT — see [`LICENSE`](https://julio92-c.github.io/contamscope/LICENSE).

------------------------------------------------------------------------

Developed at the School of Biomedical Sciences, University of West
London.
