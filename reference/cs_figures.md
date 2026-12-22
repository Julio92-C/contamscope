# Draw the report figures

Writes one PNG (300 dpi) and one `_data.csv` per figure, per platform,
`palette.csv` and the index `figures.csv`. A figure that does not apply
to the project is listed as skipped, with the reason.

## Usage

``` r
cs_figures(project, dir = NULL, stage = 1:2, verify = TRUE)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_summary()`](https://julio92-c.github.io/contamscope/reference/cs_summary.md).
  Without `dir`, it needs the `out_dir` that
  [`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
  sets.

- dir:

  Output folder; defaults to `<project$out_dir>/figures`.

- stage:

  Figure stages to draw (1, 2 or both).

- verify:

  Check the figure data against the written tables (needs a
  [`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
  output folder; uses the Python set-up of
  [`cs_verify()`](https://julio92-c.github.io/contamscope/reference/cs_verify.md)).

## Value

Index of the figures (one row per figure, with its status and caption),
invisibly; also written as `figures.csv`.
