# Check robustness across classifications

Turns the summary into statements (for example "genus X is at least 2x
higher in group A than B"; the types are `top`, `dominance`, `fold` and
`subset`), built from the first classification of each platform, and
checks each across every classification. The verdict is `"robust"`,
`"not reproduced"`, `"<platform> only"` or `"classification-dependent"`.
It also measures agreement between classifications of the same platform
and between platforms.

## Usage

``` r
cs_robust(project)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_summary()`](https://julio92-c.github.io/contamscope/reference/cs_summary.md).

## Value

`project` with `project$robust`, a list of `grid` (one row per
statement, with a logical column per classification and the verdict),
`agreement` (one row per classification: the mean, over the other
classifications of the same platform, of each one's per-library median
Bray-Curtis distance) and `cross` (comparison with the reference
classification across platforms, or `NULL` with a single platform).
