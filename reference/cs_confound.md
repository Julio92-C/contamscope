# Screen for confounding

Re-tests the `fold` and `subset` statements from
[`cs_robust()`](https://julio92-c.github.io/contamscope/reference/cs_robust.md)
per patient (collapsing each patient's libraries, and flagging a signal
that rests on one patient or one batch), within patients who gave both
the group and the reference group (paired), and tests paired similarity.
It also runs the variance screen (R2 and a permutation p per variable)
with cluster-restricted permutations, and, when a site is configured and
[`cs_decontam()`](https://julio92-c.github.io/contamscope/reference/cs_decontam.md)
has been run, compares proximal and distal sites.

## Usage

``` r
cs_confound(project, permutations = 999)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_robust()`](https://julio92-c.github.io/contamscope/reference/cs_robust.md).

- permutations:

  Number of permutations.

## Value

`project` with `project$confound`, a list of `variance`, `per_patient`,
`paired`, `paired_similarity`, `site` (each a data frame, or `NULL` when
it does not apply) and `notes` (character).
