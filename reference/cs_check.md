# Check a project before analysis

Collects every problem and stops with the full list, so one call shows
everything to fix: a group with no library in the sample sheet, no
negative controls, comparison or variable columns missing from the
sample sheet, a site setting without a site column, a classification
with no bacterial or archaeal taxa or no genus assignments, no negative
control in an output, a `precomputed` decontam method without a
decontaminated table, `batch: true` decontam or SCRuB settings that
cannot run (no batch column, libraries without a batch, a batch with
fewer than two libraries), a comparison whose `subset_group` is not one
of the groups, and SCRuB enabled without the SCRuB package or on a
precomputed table. Conditions that do not stop the analysis are reported
as warnings instead: a group missing from one output, a negative control
without reads (it counts in the control prevalence, not in the control
mean shares), a batch without a negative control, and an optional column
(`patient`, `batch`, `dna_conc`) that is entirely missing, so that check
is skipped.

## Usage

``` r
cs_check(project)
```

## Arguments

- project:

  A `cs_project` from
  [`cs_read()`](https://julio92-c.github.io/contamscope/reference/cs_read.md).

## Value

`project`, invisibly, with the warnings also appended to
`project$notes`. The function stops, with an error listing the problems,
if any are found.
