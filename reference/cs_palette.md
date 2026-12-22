# The project's colour for each taxon

One taxon-to-colour map shared by every figure, covering genera and
species. Colours pinned in the configuration's `palette` are kept; the
other taxa take colours from a fixed list in order of abundance, and
taxa beyond the list are grey.

## Usage

``` r
cs_palette(project)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_summary()`](https://julio92-c.github.io/contamscope/reference/cs_summary.md).

## Value

Data frame with `taxon`, `rank`, `order`, `colour` and `source`
(`"pinned"` or `"auto"`).
