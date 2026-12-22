# From results to report

A finished
[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
leaves tables and `findings.json`. This article takes those to a report:
it draws the figures, shows how numbers are quoted from `findings.json`,
writes the text source of the report, and then shows the two Python
tools that build it into a Word document and change it afterwards. The R
steps run on the package’s toy project; the Python steps need
[uv](https://docs.astral.sh/uv/) and are shown, not run.

## 1. Run the project

``` r

library(contamscope)
toy_cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
p <- cs_run(toy_cfg, out_dir = tempdir(), verify = FALSE, permutations = 99)
basename(p$out_dir)
#> [1] "2026-12-22_toy"
```

`p$out_dir` is the dated output folder that
[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
made inside `out_dir`. Everything below goes into it.

## 2. Draw the figures

[`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md)
writes one PNG (300 dpi) and one `_data.csv` per figure and platform,
and an index, `figures.csv`. `stage` picks the figures to draw: stage 1
is figures 01 to 07 and stage 2 the rest. `verify = TRUE` (the default)
also checks the figure data against the written tables, which needs
Python; it is switched off here.

``` r

fig_dir <- file.path(p$out_dir, "figures")
idx <- cs_figures(p, dir = fig_dir, stage = 1, verify = FALSE)
idx[idx$platform == "Short-read", c("id", "file", "status")]
#>    id                                   file  status
#> 1  01          01_rarefaction_Short-read.png written
#> 3  02 02_controls_composition_Short-read.png written
#> 5  03    03_control_vs_sample_Short-read.png written
#> 7  04        04_reads_removed_Short-read.png written
#> 9  05           05_top_genera_Short-read.png written
#> 11 06               06_stream_Short-read.png written
#> 13 07         07_core_heatmap_Short-read.png written
```

Stage 1 takes some seconds on the toy project.
[`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md)
has no argument for a subset of figures other than `stage`, so a full
call is `cs_figures(p)`, which draws both stages and runs the check.

A figure that does not apply to a project, such as the rarefaction of a
table of relative abundances, is listed as `skipped`, with the reason in
`idx$reason`. The index also holds each figure’s title and caption, and
the PNG file name. Here is figure 02, the genus composition of the
controls:

``` r

fp <- knitr::opts_chunk$get("fig.path")
if (is.null(fp)) fp <- "figures"
dir.create(fp, recursive = TRUE, showWarnings = FALSE)
png <- idx$file[idx$id == "02" & idx$platform == "Short-read"]
file.copy(file.path(fig_dir, png), fp, overwrite = TRUE)
#> [1] TRUE
idx$caption[idx$id == "02" & idx$platform == "Short-read"]
#> [1] "Controls by type: extraction: CTRL_1, CTRL_5; no-template: CTRL_3, CTRL_7; paraffin: CTRL_4, CTRL_8; PCR: CTRL_2, CTRL_6. Bars show the top genera of the controls (reads below each code); the rest are grouped as Other."
```

``` r

knitr::include_graphics(file.path(fp, png))
```

![](from-results-to-report_files/figure-html/02_controls_composition_Short-read.png)

The toy data are synthetic, so the genera in the picture mean nothing;
it only shows the layout.

## 3. Quote a number from findings.json

[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
also writes `findings.json`: one entry for every number the report may
quote. Each has an `id`, a `value`, a `unit` and the table it came from
(`source`).

``` r

fj <- jsonlite::fromJSON(file.path(p$out_dir, "findings.json"))
nrow(fj)
#> [1] 4370
head(fj[, c("id", "value", "unit", "source")])
#>                                        id value      unit               source
#> 1                                controls     8 libraries standard/samples.tsv
#> 2               libraries_per_patient|max     9 libraries standard/samples.tsv
#> 3            libraries_per_patient|median     3 libraries standard/samples.tsv
#> 4 libraries_per_patient|patients_with_one     3  patients standard/samples.tsv
#> 5          libraries_per_patient|patients    20  patients standard/samples.tsv
#> 6             short_A_R1|Normal|libraries    16 libraries           groups.csv
fj[fj$id == "short_A_R1|Normal|median_reads", c("id", "value", "unit")]
#>                               id  value  unit
#> 8 short_A_R1|Normal|median_reads 5068.5 reads
```

The `verified` column holds the result of the independent check. It is
empty here because the run used `verify = FALSE`. The ids are the tokens
of the report: writing `{{short_A_R1|Normal|median_reads}}` in the text
gives the value above, and `{{short_A_R1|Normal|top_genus_pct:.1f}}`
adds a Python format specification. The tool refuses an id that does not
exist, so a number cannot be typed with a typo.

## 4. Write the report source

[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)
writes `draft_source.md`: a skeleton with the report’s sections, the
findings as `{{id}}` tokens, the figures as `![05 Short-read]`, and
`«…»` wherever you have to write text. It needs the figures index from
section 2. It never overwrites an existing source unless
`overwrite = TRUE`, because that file is where you do your editing.

``` r

src <- cs_draft_source(p, p$out_dir)
x <- readLines(src)
length(x)
#> [1] 208
grep("^#", x, value = TRUE)[1:8]
#> [1] "# Abstract"                               
#> [2] "## Take-home messages"                    
#> [3] "# Decisions"                              
#> [4] "# Aim"                                    
#> [5] "# Data and methods"                       
#> [6] "## Cohort"                                
#> [7] "## Sequencing, classifiers and references"
#> [8] "## Contaminant assessment"
grep("top_genus_pct", x, value = TRUE)[1]
#> [1] "- Normal: libraries {{short_A_R1|Normal|libraries}}, median {{short_A_R1|Normal|median_reads}} reads, {{short_A_R1|Normal|genera}} genera; top genus {{short_A_R1|Normal|top_genus}} ({{short_A_R1|Normal|top_genus_pct:.1f}}%)."
grep("^!\\[", x, value = TRUE)[1:3]
#> [1] "![01 Short-read]" "![04 Short-read]" "![02 Short-read]"
```

[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)
places only the figures listed in `figures.csv`. This draft is partial,
because only stage 1 was drawn; for a real report, run `cs_figures(p)`
(both stages) before
[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md).

Edit the file: fill each `«…»` and keep a number as a token, so that it
stays tied to `findings.json`.
[`inst/report/README.md`](https://github.com/Julio92-C/contamscope/blob/main/inst/report/README.md)
lists the full syntax (tables, red text, comments).

## 5. Build the document

The Python tools are in `inst/report` and run under
[uv](https://docs.astral.sh/uv/). These commands are copied from
[`inst/report/README.md`](https://github.com/Julio92-C/contamscope/blob/main/inst/report/README.md).
`contamscope-draft` builds the source into `report_round1.docx`;
`--check` first reads the source without writing anything.

``` bash
uv run --project inst/report contamscope-draft path/draft_source.md            # or --check first
```

The build stops, and writes nothing, on an unknown finding, a finding
that failed the independent check, a figure that was not drawn, a bad
format or an unbalanced `{{`. It warns about numbers typed by hand and
`«…»` left in the text. It also writes `report_round1_draft_log.md`,
which lists every finding used, and it never overwrites an existing
docx.

## 6. Change the report afterwards

After you have edited the Word document, it is never regenerated.
`contamscope-round` applies each further change as a tracked change
under your name, in a new file with the round number raised by one:

``` bash
cd inst/report
uv run contamscope-round path/report_round8.docx path/round9_edits.yml
```

The edits are listed in a YAML file:

``` yaml
author: Your Name                       # required; never "Claude"
edits:
  - replace: {in: "Tissue signal versus control", old: "more abundant", new: "a larger share", nth: 1}
  - insert: {in: "as B, applied to both", after: "current references", text: "; combined test"}
```

The tool checks that rejecting its own changes gives back the input
text, and it refuses to overwrite the input or an existing output. Its
exit code is 0 when all checks passed, 1 when a check failed (the file
is kept for inspection) and 2 when nothing was written. The other edit
types, the checks and the tests are described in
[`inst/report/README.md`](https://github.com/Julio92-C/contamscope/blob/main/inst/report/README.md).
