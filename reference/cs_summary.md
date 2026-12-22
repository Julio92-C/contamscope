# Summarise composition per group

Collapses each patient to one profile before averaging, then reports per
group: top genera, prevalence, the core (genera present in every group),
the genera beneath the top, group intersections, balanced resampling of
the top share and the comparison sets.

## Usage

``` r
cs_summary(project)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_filter()`](https://julio92-c.github.io/contamscope/reference/cs_filter.md).

## Value

`project` with `project$summary`, a list named by classification; each
element is a list with `groups`, `by_group`, `top`, `beneath`, `core`,
`shared_all_but_last`, `intersections`, `resampling`, `comparisons`,
`comparison_genus`, `rel` (relative abundances), `libs` and `grp`.
