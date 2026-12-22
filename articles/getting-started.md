# Get started

contamscope runs on a configuration file and a sample sheet. The package
ships a small synthetic project.

``` r

library(contamscope)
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
#> [15] "intersections.csv"       "paired_similarity.csv"  
#> [17] "paired.csv"              "per_patient.csv"        
#> [19] "resampling.csv"          "robust_grid.csv"        
#> [21] "run_log.txt"             "site_gradient.csv"      
#> [23] "standard"                "top_genera.csv"         
#> [25] "variance_explained.csv"
head(p$decontam$classes)
#>   classification           genus sample_mean_pct control_mean_pct in_controls
#> 1     short_A_R1   Acinetobacter      13.3382983         30.62963           8
#> 2     short_A_R1     Actinomyces       0.9520400          0.00000           0
#> 3     short_A_R1 Corynebacterium       7.6438672          0.00000           0
#> 4     short_A_R1     Escherichia       4.8554354          5.00833           8
#> 5     short_A_R1   Fusobacterium       0.9449621          0.00000           0
#> 6     short_A_R1         Gemella       1.9452698          0.00000           0
#>       ratio            class rho_dna_conc
#> 1 0.4354705 control-dominant    0.8847810
#> 2       Inf  sample-enriched   -0.4146120
#> 3       Inf  sample-enriched   -0.4877729
#> 4 0.9694720 control-dominant   -0.2334853
#> 5       Inf  sample-enriched   -0.4266502
#> 6       Inf  sample-enriched   -0.4453875
```

For your own project, write a template with `cs_init("my_project")`,
edit it, and run `cs_run("my_project/contamscope.yml")`. Set
`verify = TRUE` to recompute every table independently in Python (needs
`uv` or Python with pandas).
