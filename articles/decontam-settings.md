# Choosing decontam settings

contamscope removes contaminant taxa with the R package decontam, scored
against your negative controls, and reports what that removal costs. The
settings live under `filter: decontam:` in the configuration file. This
article maps common situations to settings, shows how to read the
control-versus-sample table the package writes, and shows how to try a
different setting and compare the read accounting.

## 1. Which setting for which situation

| Situation | Setting |
|----|----|
| You have negative controls only | `method: prevalence` |
| You also have the DNA concentration of each library | `method: combined`, with `columns: dna_conc` set |
| nf-core/ampliseq already ran decontam | `method: precomputed`, and `decontaminated: true` on the classification (ampliseq adapters only) |
| Several batches, each with its own blanks | `batch: true`; `batch_combine: minimum`, `product` or `fisher` |
| A reagent variant sits inside a genus that is also real (ampliseq outputs) | `levels: [asv]` (or `[asv, genus]`) |
| Several libraries per patient, in unequal numbers | `unit: patient` |
| Contamination remains after decontam | `scrub: {enabled: true}` (needs the SCRuB package) |

Notes on each:

- `method` is one of `auto`, `prevalence`, `combined`, `precomputed` or
  `none`. The default, `auto`, uses `combined` when at least three
  sample libraries have a positive `dna_conc`, and `prevalence`
  otherwise.
- `precomputed` works only with the `ampliseq_dada2` and
  `ampliseq_kraken2` adapters. With `decontaminated: true` on the
  classification they read `decontam/decontaminated.tsv` from the
  ampliseq output folder. Other adapters ignore the key, and
  [`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md)
  then stops because there is no decontaminated table. `none` skips
  decontam altogether.
- `batch: true` needs `columns: batch`. Each batch is scored against its
  own controls, and the per-batch p-values are joined by
  `batch_combine`: `minimum` flags a taxon that fails in any one batch
  (decontam’s default), `product` and `fisher` combine the evidence. A
  batch with no control is warned about, and only the frequency test can
  score it.
- `levels` takes `asv`, `genus` and/or `species`. The default is
  `genus`. With the ampliseq adapters, `asv` keeps every ASV as its own
  row, so a contaminant variant can be removed without its genus. With
  other adapters `asv` scores whatever rows the table has, so it is only
  meaningful for ampliseq outputs.
- `unit: patient` counts presence once per patient rather than per
  library. Both results are always written; the setting picks the one
  the removal follows. `scrub` is applied after decontam and is not
  available for precomputed tables.
- `threshold` (default 0.1) is decontam’s probability cut-off: a taxon
  with a smaller p-value is flagged. `libraries: groups` (the default)
  scores the grouped samples and the controls; `all` scores every
  library in that classification’s table.

## 2. Reading the class table

Run the toy project first.

``` r

library(contamscope)
toy_cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
p <- cs_run(toy_cfg, out_dir = tempdir(), verify = FALSE, permutations = 99)
cl <- p$decontam$classes
names(cl)
#> [1] "classification"   "genus"            "sample_mean_pct"  "control_mean_pct"
#> [5] "in_controls"      "ratio"            "class"            "rho_dna_conc"
table(cl$class)
#> 
#> control-dominant  sample-enriched           shared 
#>               12              104               20
```

`p$decontam$classes` has one row per classification and genus: the mean
relative abundance of the genus in samples (`sample_mean_pct`, averaged
per patient) and in controls (`control_mean_pct`), the number of
controls it appears in, their ratio, and a class. The class is set from
the ratio and the `enrichment_fold` setting (default 5):

- `sample-enriched`: absent from the controls, or at least
  `enrichment_fold` times more abundant in samples than in the controls.
- `shared`: at least as abundant in samples as in controls, but by less
  than that fold.
- `control-dominant`: less abundant in samples than in controls.

A control without reads has no composition, so `control_mean_pct` is the
mean over the controls that have reads assigned to a genus. An empty
control still counts in the control prevalence of figure 03, and
[`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md)
names it in a warning that is kept in `run_log.txt`. decontam leaves
empty libraries out by itself, so its p-values do not depend on them.

`rho_dna_conc` is the Spearman correlation of the genus’s relative
abundance with the library’s DNA concentration. A contaminant tends to
rise as the input DNA falls, so a strongly negative value supports a
contaminant call, and a strongly positive one is a reason to be careful.
It is `NA` when fewer than three libraries have a concentration.

``` r

cols <- c("classification", "genus", "sample_mean_pct", "control_mean_pct", "in_controls", "class", "rho_dna_conc")
x <- cl[cl$classification == "short_A_R1", cols]
x <- x[order(x$class, -x$control_mean_pct), ]
x[!duplicated(x$class), ]   # the top row of each class
#>    classification          genus sample_mean_pct control_mean_pct in_controls
#> 1      short_A_R1  Acinetobacter        13.33830        30.629626           8
#> 15     short_A_R1  Streptococcus        17.09845         3.064185           8
#> 14     short_A_R1 Staphylococcus        28.64311        10.174615           8
#>               class rho_dna_conc
#> 1  control-dominant     0.884781
#> 15  sample-enriched    -0.438361
#> 14           shared    -0.449014
```

In the `control-dominant` row, `rho_dna_conc` is strongly positive: that
genus rises with DNA concentration, the opposite of the usual
contaminant pattern, so look at it before deciding what it is. Genera
that are `control-dominant` or `shared`, and that correlate with DNA
concentration, are the ones to look at first.

## 3. Thresholds

`p$decontam$thresholds` shows what each threshold would do, so you can
see how sensitive the result is before fixing one. It has one row per
classification, method, unit, level and threshold, with the number of
taxa `flagged` and `sample_read_pct`, the percentage of sample reads
that those taxa carry.

``` r

th <- p$decontam$thresholds
names(th)
#> [1] "classification"  "method"          "unit"            "level"          
#> [5] "threshold"       "flagged"         "sample_read_pct"
th[th$classification == "short_A_R1" & th$unit == "library",
   c("method", "level", "threshold", "flagged", "sample_read_pct")]
#>       method level threshold flagged sample_read_pct
#> 1 prevalence genus      0.01       0        0.000000
#> 2 prevalence genus      0.10       0        0.000000
#> 3 prevalence genus      0.50       1        5.396601
#> 7   combined genus      0.01       1        7.987205
#> 8   combined genus      0.10       1        7.987205
#> 9   combined genus      0.50       1        7.987205
```

The columns to compare are `flagged` and `sample_read_pct`: a threshold
that adds one taxon carrying most of the reads is a large step; one that
adds several rare taxa costs little. `prevalence` and `combined` are
both shown, so you can see what DNA concentration adds. The thresholds
tabulated are 0.01, 0.1 and 0.5, and the configured one.

## 4. Try a setting

To compare two settings, copy the project, change the YAML and filter
again. Nothing in the original folder is touched. Here the copy switches
decontam from `auto` (which used `combined` on this project) to
`prevalence`:

``` r

dir.create(tmp <- file.path(tempdir(), "try"))
invisible(file.copy(dirname(toy_cfg), tmp, recursive = TRUE))
cfg2 <- file.path(tmp, "toy", "contamscope.yml")
y <- yaml::read_yaml(cfg2)
y$filter$decontam$method <- "prevalence"
yaml::write_yaml(y, cfg2)
q <- cs_filter(cs_check(cs_read(cfg2)))
```

``` r

a <- p$filtered[[1]]$steps
b <- q$filtered[[1]]$steps
data.frame(step = a$step, auto = round(a$pct, 2), prevalence = round(b$pct, 2))
#>                         step  auto prevalence
#> 1 non-bacterial / unassigned  5.05       5.05
#> 2   taxon below read minimum  0.00       0.00
#> 3             removed genera  2.73       2.73
#> 4                   decontam  7.37       0.00
#> 5      libraries below depth  0.00       0.00
#> 6                   retained 84.86      92.22
c(auto = p$filtered[[1]]$method, new = q$filtered[[1]]$method)
#>         auto          new 
#>   "combined" "prevalence"
p$filtered[[1]]$removed
#> [1] "Ralstonia"
q$filtered[[1]]$removed
#> character(0)
```

`pct` is the share of the sample reads each step removed. Changing the
method moves reads between the `decontam` step and `retained`; the steps
before it are unchanged. Compare the taxa named in `removed` before
accepting a setting: the number of reads says how much was lost, and the
names say what.

Once you have settled on a setting, put it in the real configuration,
run
[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
and keep the output folder. The configuration is copied into the
outputs, so the setting travels with the results.
