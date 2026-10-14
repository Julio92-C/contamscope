# contamscope

Exploratory taxonomy and contaminant assessment for low-biomass microbiome data. It reads several pipelines'
outputs into one format and applies one filter. It then assesses the negative controls (decontam prevalence or
combined with DNA concentration), summarises composition along the sample groups, and checks every finding across
classifications, patients and batches. An independent Python script recomputes, from the raw tables, the libraries,
genera, median reads, top genera, core, shared genera, high-load shares and every read-accounting step; decontam
scores, the robustness verdicts and the per-patient checks are not recomputed.

## Install
```r
install.packages(c("yaml", "jsonlite", "vegan")); BiocManager::install("decontam")
# from the repo folder:
install.packages(".", repos = NULL, type = "source")
```

## Quick start
```r
library(contamscope)
cs_init("my_project")                    # writes my_project/contamscope.yml; fill it in
p <- cs_run("my_project/contamscope.yml") # CSVs + findings.json + verification in out_dir
```
To try it on the bundled synthetic data:
`cs_run(system.file("extdata", "toy", "contamscope.yml", package = "contamscope"), out_dir = tempdir())`

## Shotgun data

Shotgun profiler outputs are classifications like any other (spec `docs/specs/2026-10-14-shotgun-adapters-design.md`):

| `adapter:` | Input |
|---|---|
| `kraken2` | a folder of per-sample Kraken2 reports or Bracken reports (`bracken -w`); `pattern:` and `sample_regex:` pick the files and the library code |
| `taxpasta` | nf-core/taxprofiler's merged taxpasta table, made with `--add-lineage --add-rank-lineage` (and `--add-rank` for MetaPhlAn/mOTUs); `profiler:` names the profiler |
| `metaphlan` | a merged MetaPhlAn 3/4 table, or a folder of profiles (`-t rel_ab_w_read_stats` gives estimated reads) |

taxprofiler names Kraken2 reports `<sample>_<db>.kraken2.kraken2.report.txt`; take the library code with
`sample_regex: "^(.+)_<db>\\."` (the first group is the code).

Unclassified, host (phylum Chordata) and other non-bacterial reads are separate filter steps. Relative abundances are
scaled to parts per million: the read thresholds then apply to parts per million and rarefaction is skipped.

## Figures

After `p <- cs_run("contamscope.yml")`, run `cs_figures(p)`. It writes, in `<output folder>/figures/`:
one PNG per figure and platform (2×2 panels, one per classification), a `_data.csv` with the numbers plotted,
`palette.csv` (one colour per taxon for the whole project) and `figures.csv` (title, caption skeleton, and any
figure skipped with the reason). Figures 04, 05 and 07 are re-checked independently (`verify_figures.csv`).

Optional config keys: `labels` (the words for samples and controls, e.g. `sample: BAL`), `palette` (pinned taxon
colours, quoted `"#RRGGBB"`), `group_colours`. Stage 1 (`stage = 1`) draws figures 01–07; stage 2 (`stage = 2`) draws 08 beneath the dominant, 09 UpSet,
10 comparison sets (needs `comparisons`), 11 species within genus (needs a species rank), 12 cross-platform (one
figure for the project; needs two platforms and `cs_robust`) and 13 reference share (needs two references for one
classifier on a platform). A figure whose condition fails is listed in `figures.csv` as skipped with the reason.

Design: `docs/specs/2026-10-07-contamscope-design.md`.

## Report draft

`cs_draft_source(project, dir)` writes the report skeleton (`draft_source.md`): every number a token naming a
finding, figures placed, «…» where text is to be written. `contamscope-draft` builds `report_round1.docx` from it;
see `inst/report/README.md`.

## Report rounds

Tracked-change rounds on a report you have already edited: see `inst/report/README.md`
(`uv run --project inst/report contamscope-round <input.docx> <edits.yml>`).
