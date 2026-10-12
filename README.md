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

Design: `docs/specs/2026-10-07-contamscope-design.md`.

## Report rounds

Tracked-change rounds on a report you have already edited: see `inst/report/README.md`
(`uv run --project inst/report contamscope-round <input.docx> <edits.yml>`).
