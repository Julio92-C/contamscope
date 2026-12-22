# Write every output table

Writes the CSV tables (`filter_steps.csv`, `decontam_flags.csv`,
`decontam_thresholds.csv`, `decontam_classes.csv`,
`decontam_scores.csv`, `scrub_p.csv`, the summary tables such as
`groups.csv` and `top_genera.csv`, `robust_grid.csv`, `agreement.csv`,
`cross_platform.csv`, `variance_explained.csv`, `per_patient.csv`,
`paired.csv`, `paired_similarity.csv` and `site_gradient.csv`; a table
that does not apply is skipped). It also writes the standard-format
inputs for the independent check in `standard/` (sample sheet, counts
and lineage per classification, removed taxa and `params.json`),
`findings.json` and `run_log.txt`.

## Usage

``` r
cs_write(project, dir)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_confound()`](https://julio92-c.github.io/contamscope/reference/cs_confound.md).

- dir:

  Output folder (created if needed).

## Value

`dir`, invisibly.
