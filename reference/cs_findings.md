# Findings as tokens

Every number a report may quote, as a list of findings. Each finding has
an `id`, a `value`, a `unit`, the `classification` and `group` it
belongs to (`NA` when it does not), the `source` table it comes from and
a `verified` flag (`NA` until
[`cs_verify()`](https://julio92-c.github.io/contamscope/reference/cs_verify.md)
has run). Covers library, genus and read counts per group, the leading
and beneath-control genera, the core, group intersections, resampling,
comparison sets, the robustness and confounding results and the settings
used.
[`cs_write()`](https://julio92-c.github.io/contamscope/reference/cs_write.md)
saves the list as `findings.json`.

## Usage

``` r
cs_findings(project)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_confound()`](https://julio92-c.github.io/contamscope/reference/cs_confound.md).

## Value

A list of findings.
