# Apply the filter

For each classification, works through the steps below and records the
sample reads each one removes in `steps`, in this order: reads that are
not Bacteria or Archaea (split into unclassified, host and other
non-bacterial for shotgun tables), taxa below the read minimum,
configured genera and species, decontam contaminants (flagged at genus,
species or ASV level), and SCRuB's share when enabled. Libraries whose
remaining depth is below the floor (`filter$min_lib_reads`, which may
differ by group) are then left out of the analysis libraries. With the
`precomputed` method, the decontaminated table supplied by the adapter
is used and its removed reads are the first step.

## Usage

``` r
cs_filter(project)
```

## Arguments

- project:

  A `cs_project` after
  [`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md).

## Value

`project` with `project$filtered`, one list per classification (named by
classification id) holding the tables (`raw_all`, `raw`, `filt`), the
`method` used, the `steps` data frame, the decontam `flags` and
`removed` taxa, `decontam_input` (the table and libraries that decontam
scored), the libraries (`sample_libs`, `controls`, `analysis_libs`) and
the SCRuB results (`pre_scrub`, the table before SCRuB; `scrub`, its
per-library p-values; `scrub_skipped`, the batches it skipped). The
three SCRuB elements are empty unless SCRuB ran.
