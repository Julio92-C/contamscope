# Lineage of every taxon in a Kraken2 report

Builds the seven ranks (D, P, C, O, F, G, S) of each line from the
report's indentation. Needed for custom databases, for which ampliseq
leaves the rank columns empty. Only lines with exactly these rank codes
fill a column (sub-ranks such as `S1` do not); a rank the line does not
have is `NA`. The exception is the domain: when it is missing under an
NCBI "acellular root" (rank `R`), the top-level name (for example
`Viruses`) fills `D`.

## Usage

``` r
kraken2_report_lineage(report)
```

## Arguments

- report:

  Path to a Kraken2 or Bracken report, or the report already read as a
  data frame (with the columns `pct`, `clade`, `direct`, `rank`, `taxid`
  and `name`).

## Value

A character matrix with one row per report line (row names are the
taxonomy ids) and columns `D`, `P`, `C`, `O`, `F`, `G`, `S`.

## Examples

``` r
f <- system.file("extdata", "shotgun", "kraken2", "S1.kraken2.report.txt", package = "contamscope")
head(kraken2_report_lineage(f))
#>        D          P                C                     O  F  G  S 
#> 0      NA         NA               NA                    NA NA NA NA
#> 1      NA         NA               NA                    NA NA NA NA
#> 131567 NA         NA               NA                    NA NA NA NA
#> 2      "Bacteria" NA               NA                    NA NA NA NA
#> 1224   "Bacteria" "Pseudomonadota" NA                    NA NA NA NA
#> 1236   "Bacteria" "Pseudomonadota" "Gammaproteobacteria" NA NA NA NA
```
