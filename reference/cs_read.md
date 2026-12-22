# Read every classification of a project

First step of
[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md):
reads the sample sheet and each classification's output through its
adapter. It stops if no classification output is found.

## Usage

``` r
cs_read(config)
```

## Arguments

- config:

  Path to `contamscope.yml`, or a configuration from
  [`cs_config()`](https://julio92-c.github.io/contamscope/reference/cs_config.md).

## Value

A `cs_project`: a list with `config`, `samples`, `tables` (one
[`cs_table()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
per classification, named by its `id`), `pending` (ids of the
classifications whose output was not found) and `notes`.

## Examples

``` r
p <- cs_read(system.file("extdata", "toy", "contamscope.yml", package = "contamscope"))
names(p$tables)
#> [1] "short_A_R1" "short_A_R2" "short_B_R1" "short_B_R2" "long_A_R1" 
#> [6] "long_A_R2"  "long_B_R1"  "long_B_R2" 
```
