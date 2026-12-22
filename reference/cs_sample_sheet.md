# Read the sample sheet

Read the sample sheet

## Usage

``` r
cs_sample_sheet(cfg)
```

## Arguments

- cfg:

  A configuration from
  [`cs_config()`](https://julio92-c.github.io/contamscope/reference/cs_config.md).

## Value

Data frame with one row per library and the columns `sample_code`,
`is_control` (logical), `group` (a factor with the levels of
`cfg$groups`; controls and groups not listed are `NA`), `patient`,
`batch`, `run`, `control_type`, `site` (character, `NA` when not mapped
in `columns`) and `dna_conc` (numeric), followed by any extra columns of
the sheet; parsing notes in `attr(, "notes")`.
