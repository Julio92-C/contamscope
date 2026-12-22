# The standard contamscope table

Every adapter returns this format: a count matrix (features x libraries)
and a lineage table with one column per rank in
[CS_RANKS](https://julio92-c.github.io/contamscope/reference/CS_RANKS.md).
Names are cleaned (placeholders such as empty strings, `"NA"`, `"nan"`,
`"NaN"`, `"Unknown"` and `"unknown"`, and names ending in `_none`,
become missing), ranks absent from `lineage` are filled with missing
values, and a missing domain becomes `"unassigned"`.

## Usage

``` r
cs_table(
  counts,
  lineage,
  id = "table",
  platform = NA_character_,
  classifier = NA_character_,
  reference = NA_character_
)

cs_meta(tab, what)

cs_rows(tab, keep)

cs_cols(tab, cols)

cs_collapse(tab)
```

## Arguments

- counts:

  Matrix or data frame of read counts, features in rows and libraries in
  columns. Rows without names are called `f1`, `f2`, ...

- lineage:

  Data frame with one row per feature and a column for each rank in
  [CS_RANKS](https://julio92-c.github.io/contamscope/reference/CS_RANKS.md)
  (column names are lower-cased).

- id, platform, classifier, reference:

  Labels stored as attributes of the table.

- tab:

  A `cs_table`.

- what:

  Name of the attribute: `"id"`, `"platform"`, `"classifier"`,
  `"reference"` or `"notes"`.

- keep:

  Row index (logical, numeric or names) of the features to keep.

- cols:

  Column index of the libraries to keep.

## Value

A `cs_table`: a list with `counts` (numeric matrix) and `lineage` (data
frame); `cs_meta()` returns the attribute value.

## Details

`cs_meta()` reads one attribute; `cs_rows()` keeps features; `cs_cols()`
keeps libraries; `cs_collapse()` sums features that share the full
lineage (for example ASVs with the same taxonomy).
