# Assess the negative controls

Scores exactly what the filter scored (its input table, libraries and
levels). Classifies each genus by its mean abundance in samples versus
controls as `"sample-enriched"`, `"shared"` or `"control-dominant"`, and
tabulates how many taxa, and what share of sample reads, each decontam
threshold would flag, for each method and unit. The control mean is over
the controls that have reads assigned to a genus: an empty control has
no composition.

## Usage

``` r
cs_decontam(project, thresholds = c(0.01, 0.1, 0.5))
```

## Arguments

- project:

  A `cs_project` after
  [`cs_filter()`](https://julio92-c.github.io/contamscope/reference/cs_filter.md).

- thresholds:

  decontam thresholds to tabulate (the configured threshold is always
  added).

## Value

`project` with `project$decontam`, a list of three data frames:
`thresholds` (flagged taxa and sample read percentage per
classification, method, unit, level and threshold), `scores` (decontam
p-values, prevalence counts and the Spearman correlation with DNA
concentration, per taxon) and `classes` (the genus classes).
