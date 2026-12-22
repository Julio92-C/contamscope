# Resolve a path from the configuration

Resolve a path from the configuration

## Usage

``` r
cs_path(cfg, p)
```

## Arguments

- cfg:

  A configuration from
  [`cs_config()`](https://julio92-c.github.io/contamscope/reference/cs_config.md).

- p:

  A path; absolute paths (drive letter, leading `/`, `~` or `\`) are
  returned unchanged, relative ones are taken from `cfg$base_dir`.

## Value

The resolved path.
