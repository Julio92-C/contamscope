# Input adapters

The readers behind a classification's `adapter` setting: `generic_tsv`,
`biom`, `ampliseq_dada2`, `ampliseq_kraken2`, `wf16s` (amplicon) and
`kraken2`, `taxpasta`, `metaphlan` (shotgun).

## Usage

``` r
cs_adapters()
```

## Value

A named list of functions; the names are the allowed `adapter` values.

## Examples

``` r
names(cs_adapters())
#> [1] "generic_tsv"      "biom"             "ampliseq_dada2"   "ampliseq_kraken2"
#> [5] "wf16s"            "kraken2"          "taxpasta"         "metaphlan"       
```
