# Read and validate a contamscope configuration

Reads the YAML file, fills defaults and stops with a message naming the
problem for any invalid setting (groups, classifications, filter,
decontam, SCRuB, figure options, colours). A key it does not know, such
as a misspelled setting, also stops it; unknown keys and unknown
adapters are all listed in one error.

## Usage

``` r
cs_config(path)
```

## Arguments

- path:

  Path to `contamscope.yml`.

## Value

The configuration as a list, with `base_dir` (the file's folder, against
which relative paths resolve) and `config_md5`.

## See also

[`cs_init()`](https://julio92-c.github.io/contamscope/reference/cs_init.md)
writes a commented template.
