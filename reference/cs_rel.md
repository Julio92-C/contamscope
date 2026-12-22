# Relative abundance per library

Relative abundance per library

## Usage

``` r
cs_rel(m)
```

## Arguments

- m:

  Numeric count matrix, taxa x libraries.

## Value

`m` with each column divided by its total; a column whose total is below
one (including zero) is divided by one, so an empty column stays zero.
