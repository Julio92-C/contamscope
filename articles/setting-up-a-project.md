# Setting up a project

A contamscope project is a folder with three kinds of input: a sample
sheet (one row per library), one count table per classification, and a
configuration file that names them. This article writes a template,
explains the sample sheet and the classifications, runs the package’s
synthetic toy project and shows how to check a project before running
it.

## 1. Write a template

[`cs_init()`](https://julio92-c.github.io/contamscope/reference/cs_init.md)
copies a commented configuration file into an existing folder. Every
option is listed in it, with a short comment, so it doubles as the
option reference.

``` r

library(contamscope)
d <- file.path(tempdir(), "my_project")
dir.create(d)
cs_init(d)
cat(readLines(file.path(d, "contamscope.yml"), n = 12), sep = "\n")
#> # contamscope configuration — paths are relative to this file unless absolute.
#> project: my_project
#> sample_sheet: metadata.tsv            # one row per library, tab-separated
#> 
#> columns:                              # sample-sheet column names
#>   sample_code: sample_code            # required: matches the column names of the count tables
#>   group: group                        # required: values listed under 'groups' (others are ignored)
#>   is_control: is_control              # required: TRUE/FALSE, yes/no or 1/0
#>   patient: patient                    # optional: per-patient checks
#>   batch: batch                        # optional: batch checks
#>   run: run                            # optional: sequencing run
#>   control_type: control_type          # optional: shown with each control
```

Edit the file, then run it with `cs_run("my_project/contamscope.yml")`.
Paths inside the file are relative to the file itself, unless they are
absolute.

## 2. The sample sheet

The sample sheet is a tab-separated file with one row per library,
controls included. The `columns:` block of the configuration maps
contamscope’s names to your column names, so the sheet can use any
headings.

| Key | Needed | What it enables |
|----|----|----|
| `sample_code` | required | Matches each row to a column of the count tables. |
| `group` | required | The biological group. Only values listed under `groups:` are analysed; other rows are ignored. |
| `is_control` | required | `TRUE`/`FALSE`, `yes`/`no` or `1`/`0`. Marks the negative controls. |
| `patient` | optional | Per-patient checks, and the `unit: patient` decontam setting. |
| `batch` | optional | Batch checks, and per-batch decontam (`batch: true`). |
| `run` | optional | Sequencing run. |
| `control_type` | optional | Shown next to each control. |
| `dna_conc` | optional | Enables decontam’s combined method (frequency on DNA concentration). |
| `site` | optional | The proximal/distal check; used with the `site:` setting. |

If an optional column is entirely missing, the checks that need it are
skipped and a warning says so. The toy project’s sheet looks like this:

``` r

sheet <- system.file("extdata", "toy", "sample_sheet.tsv", package = "contamscope")
head(read.delim(sheet), 4)
#>   patient  group sample_code batch dna_conc      site outcome sex smoking
#> 1     P01 Normal     P01_N_1    B2     15.3 Segmental           M  Former
#> 2     P02 Normal     P02_N_1    B3     16.5   Trachea           M Current
#> 3     P03 Normal     P03_N_1    B1     23.1 Segmental           F  Former
#> 4     P04 Normal     P04_N_1    B2     12.3   Trachea           M Current
#>   is_control control_type
#> 1      FALSE             
#> 2      FALSE             
#> 3      FALSE             
#> 4      FALSE
```

The negative controls are rows with `is_control` true; they have no
`group` of their own.

## 3. Classifications

A classification is one pipeline output: one count table, from one
platform, classifier and reference. List each under `classifications:`.
Every entry needs an `id`, a `platform`, an `adapter` and a `path`;
`classifier` and `reference` are labels used in figures and tables.

The `adapter` says how to read the output. The allowed values are:

``` r

names(cs_adapters())
#> [1] "generic_tsv"      "biom"             "ampliseq_dada2"   "ampliseq_kraken2"
#> [5] "wf16s"            "kraken2"          "taxpasta"         "metaphlan"
```

`generic_tsv` accepts any count table with a lineage, whatever the
platform (the toy project uses it for both its short- and long-read
tables). `biom`, `ampliseq_dada2`, `ampliseq_kraken2` and `wf16s` read
amplicon outputs, and `kraken2`, `taxpasta` and `metaphlan` read shotgun
outputs. The first classification listed for each platform is that
platform’s principal one: the report and the main tables follow it, and
the others are used to test whether the findings depend on the
classifier or reference.

The toy project has eight classifications, two platforms times two
classifiers times two references:

``` r

toy_cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
cfg <- yaml::read_yaml(toy_cfg)
do.call(rbind, lapply(cfg$classifications, function(x) as.data.frame(x[c("id", "platform", "adapter", "classifier", "reference")])))[1:4, ]
#>           id   platform     adapter classifier reference
#> 1 short_A_R1 Short-read generic_tsv          A        R1
#> 2 short_A_R2 Short-read generic_tsv          A        R2
#> 3 short_B_R1 Short-read generic_tsv          B        R1
#> 4 short_B_R2 Short-read generic_tsv          B        R2
```

## 4. Run

[`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
reads, checks, filters, scores and writes the result tables (CSV files
and `findings.json`). Figures and the report draft are separate steps
([`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md),
[`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)).
Here it runs on the toy project without the optional Python
verification, with 99 permutations so it is quick:

``` r

p <- cs_run(toy_cfg, out_dir = tempdir(), verify = FALSE, permutations = 99)
basename(p$out_dir)
#> [1] "2027-01-02_toy"
head(list.files(p$out_dir), 8)
#> [1] "agreement.csv"        "beneath.csv"          "comparison_genus.csv"
#> [4] "comparison_sets.csv"  "core.csv"             "cross_platform.csv"  
#> [7] "decontam_classes.csv" "decontam_flags.csv"
```

Outputs go to `<out_dir>/<date>_<project>`, where `out_dir` is the
argument or, if omitted, the configuration’s `out_dir`. A new run on
another day writes a new folder; an earlier one is never overwritten.

### Read accounting

Every read of every sample library is accounted for. `p$filtered` holds
one element per classification, and its `steps` data frame gives the
reads each filtering step removed, in order, with `pct` the share of the
sample reads that went into the filter.

``` r

p$filtered[[1]]$steps
#>                         step  reads          pct
#> 1 non-bacterial / unassigned  19535  5.046030336
#> 2   taxon below read minimum      6  0.001549843
#> 3             removed genera  10574  2.731339891
#> 4                   decontam  28516  7.365886923
#> 5      libraries below depth      0  0.000000000
#> 6                   retained 328505 84.855193007
```

The steps are: reads that are not Bacteria or Archaea; taxa below
`min_reads_taxon`; genera listed in `remove_genera` (and species in
`remove_species`); the taxa decontam flagged; libraries left below the
depth floor (`min_lib_reads`); and `retained`, what the analysis uses. A
`SCRuB` step appears after `decontam` when it is enabled. The steps sum
to the sample reads in the table, so nothing disappears unrecorded.

## 5. Check before running

[`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md)
takes a project from
[`cs_read()`](https://julio92-c.github.io/contamscope/reference/cs_read.md)
and looks for problems before any analysis. It collects every problem
and stops once with the whole list: a group with no library in the
sample sheet, no negative controls, a comparison or variable column
missing from the sheet, a classification with no bacterial taxa, a
`precomputed` decontam method without a decontaminated table,
`batch: true` without a batch column, and SCRuB enabled without the
SCRuB package. Conditions that do not stop the analysis, such as a group
missing from one output, a negative control without reads, a batch
without a negative control or an optional column that is absent, are
warnings instead, also kept in `project$notes`.

``` r

pr <- cs_read(toy_cfg)
chk <- cs_check(pr)
head(chk$notes, 2)
#> [1] "long_A_R1: 14 sample-sheet libraries are absent from this output"
#> [2] "long_A_R2: 14 sample-sheet libraries are absent from this output"
```

The notes come from
[`cs_read()`](https://julio92-c.github.io/contamscope/reference/cs_read.md):
in the toy project, each long-read output lacks 14 of the sample sheet’s
libraries, which is recorded and does not stop the analysis. To see the
stop behaviour, add a group that has no libraries to a copy of the
configuration:

``` r

bad <- file.path(tempdir(), "toy_bad")
invisible(file.copy(dirname(toy_cfg), tempdir(), recursive = TRUE))
invisible(file.rename(file.path(tempdir(), "toy"), bad))
y <- yaml::read_yaml(file.path(bad, "contamscope.yml"))
y$groups <- c(y$groups, "Unseen")
yaml::write_yaml(y, file.path(bad, "contamscope.yml"))
res <- tryCatch(cs_check(cs_read(file.path(bad, "contamscope.yml"))), error = function(e) conditionMessage(e))
cat(res)
#> cs_check found problems:
#> - group 'Unseen' has no library in the sample sheet
```
