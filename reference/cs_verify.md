# Verify the outputs independently

Recomputes the written tables in Python (pandas), separately from the R
code, and compares. Uses the configuration's `verify$python`, else
`uv run --no-project --with pandas python` when `uv` is installed, else
`python`. Writes `verify_results.csv` and `verify_log.txt` to `dir`,
sets each finding's `verified` flag in `findings.json` and adds a line
to `run_log.txt`.

## Usage

``` r
cs_verify(project, dir)
```

## Arguments

- project:

  A `cs_project` whose outputs were written by
  [`cs_write()`](https://julio92-c.github.io/contamscope/reference/cs_write.md).

- dir:

  The output folder.

## Value

`project` with `project$verify` (one row per check); warns if any check
fails. When the verification does not run, it warns and returns
`project` unchanged, or stops if the configuration has
`verify: {required: true}` (the tables are already written).
