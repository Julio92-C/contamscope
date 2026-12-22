# Write the report skeleton

Writes `draft_source.md` for the `contamscope-draft` tool (in
`inst/report`), with findings as `{{id}}` tokens and placeholders marked
with guillemets for text still to write. The figures index written by
[`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md)
must exist.

## Usage

``` r
cs_draft_source(
  project,
  dir,
  figures = file.path(dir, "figures"),
  overwrite = FALSE
)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md).

- dir:

  Output folder.

- figures:

  Folder holding the figures from
  [`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md)
  (and its `figures.csv`).

- overwrite:

  Replace an existing `draft_source.md` (it may have been edited);
  otherwise the function stops.

## Value

Path of `draft_source.md`, invisibly.
