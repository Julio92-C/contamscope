# Counts at one rank

Counts at one rank

## Usage

``` r
cs_rank(tab, rank = "genus", libs = colnames(tab$counts))
```

## Arguments

- tab:

  A `cs_table`.

- rank:

  One of
  [CS_RANKS](https://julio92-c.github.io/contamscope/reference/CS_RANKS.md),
  or `"asv"` for the table's own rows.

- libs:

  Libraries (column names) to include.

## Value

Numeric matrix, taxa x `libs`. Features without a name at `rank` and
taxa absent from all `libs` are dropped.
