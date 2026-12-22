# Run the whole analysis

[`cs_read()`](https://julio92-c.github.io/contamscope/reference/cs_read.md),
[`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md),
[`cs_filter()`](https://julio92-c.github.io/contamscope/reference/cs_filter.md),
[`cs_decontam()`](https://julio92-c.github.io/contamscope/reference/cs_decontam.md),
[`cs_summary()`](https://julio92-c.github.io/contamscope/reference/cs_summary.md),
[`cs_robust()`](https://julio92-c.github.io/contamscope/reference/cs_robust.md)
and
[`cs_confound()`](https://julio92-c.github.io/contamscope/reference/cs_confound.md),
then
[`cs_write()`](https://julio92-c.github.io/contamscope/reference/cs_write.md)
into `<out_dir>/<date>_<project>`, then the independent verification.
Figures and the report skeleton are separate steps
([`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md),
[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)).

## Usage

``` r
cs_run(config, out_dir = NULL, verify = TRUE, permutations = 999)
```

## Arguments

- config:

  Path to `contamscope.yml`, or a configuration from
  [`cs_config()`](https://julio92-c.github.io/contamscope/reference/cs_config.md).

- out_dir:

  Output folder; defaults to the configuration's `out_dir`.

- verify:

  Run
  [`cs_verify()`](https://julio92-c.github.io/contamscope/reference/cs_verify.md).

- permutations:

  Number of permutations for
  [`cs_confound()`](https://julio92-c.github.io/contamscope/reference/cs_confound.md).

## Value

The `cs_project`, invisibly, with `out_dir` set (and `verify` when the
verification ran).

## Examples

``` r
# \donttest{
cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
p <- cs_run(cfg, out_dir = tempdir(), verify = FALSE, permutations = 99)
list.files(p$out_dir)
#>  [1] "agreement.csv"           "beneath.csv"            
#>  [3] "comparison_genus.csv"    "comparison_sets.csv"    
#>  [5] "core.csv"                "cross_platform.csv"     
#>  [7] "decontam_classes.csv"    "decontam_flags.csv"     
#>  [9] "decontam_scores.csv"     "decontam_thresholds.csv"
#> [11] "filter_steps.csv"        "findings.json"          
#> [13] "genus_by_group.csv"      "groups.csv"             
#> [15] "intersections.csv"       "paired.csv"             
#> [17] "paired_similarity.csv"   "per_patient.csv"        
#> [19] "resampling.csv"          "robust_grid.csv"        
#> [21] "run_log.txt"             "site_gradient.csv"      
#> [23] "standard"                "top_genera.csv"         
#> [25] "variance_explained.csv" 
# }
```
