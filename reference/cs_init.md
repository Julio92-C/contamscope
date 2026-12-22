# Write a template configuration

Copies the package's commented `contamscope.yml` into `dir`.

## Usage

``` r
cs_init(dir = ".", overwrite = FALSE)
```

## Arguments

- dir:

  Existing folder to write into.

- overwrite:

  Replace an existing `contamscope.yml`; otherwise an existing file is
  an error.

## Value

The path written, invisibly.

## Examples

``` r
d <- tempfile(); dir.create(d)
cs_init(d)
```
