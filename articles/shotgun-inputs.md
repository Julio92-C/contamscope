# Shotgun inputs

Shotgun metagenomic profilers write one report per library, or one
merged table. contamscope reads three kinds through its own adapters:
Kraken2 or Bracken reports, nf-core/taxprofiler’s taxpasta tables, and
MetaPhlAn profiles. This article sets up a small project with all three,
shows the extra keys each needs, and explains the filter steps that only
shotgun tables have. It uses the shotgun files shipped with the package:
three libraries (`S1`, `S2` and one control, `C1`).

## 1. The three adapters

All three are listed in
[`?cs_adapters`](https://julio92-c.github.io/contamscope/reference/cs_adapters.md).
They share the sample-sheet and classification keys of any project
(`id`, `platform`, `classifier`, `reference`, `path`) and add the
following.

| Adapter | `path` | Extra keys | Counts are |
|----|----|----|----|
| `kraken2` | A folder of reports, or a glob such as `reports/*report*` | `pattern` (folders only), `sample_regex` (file names) | Reads assigned directly to each taxon |
| `taxpasta` | One merged table | `profiler` (required), `sample_regex` (column names) | Reads (`profiler` kraken2, bracken, krakenuniq, centrifuge or kaiju), or relative abundances for `metaphlan` and `motus` |
| `metaphlan` | A folder of profiles, or one merged table | `pattern` (folders only), `sample_regex` (file names for a folder, column names for a merged table) | Estimated reads, or relative abundances |

- `kraken2` takes the library code from each file name: by default the
  text before the first dot, so `S1.kraken2.report.txt` is library `S1`.
  When `path` is a folder, `pattern` selects the files (default
  `*report*`). When `path` is a glob, the glob does the selecting and
  `pattern` is not used. `sample_regex` is a regular expression whose
  first group is the library code, matched against the file names. The
  reports may have six columns, or eight when Kraken2 was run with
  `--report-minimizer-data`. A Bracken report has no unclassified line,
  and a note says so.
- `taxpasta` needs `profiler:`, the tool that made the table: `kraken2`,
  `bracken`, `krakenuniq`, `centrifuge`, `kaiju`, `metaphlan` or
  `motus`. The first five hold read counts. The last two hold cumulative
  abundances at every rank, so only the species rows are kept, scaled to
  parts per million. A `metaphlan` or `motus` table needs the `rank`
  column (taxpasta’s `--add-rank`). Here `sample_regex` is applied to
  the sample column names, not to file names.
- `metaphlan` reads species rows only. From a folder of profiles that
  carry the `estimated_number_of_reads_from_the_clade` column it gives
  reads, and `pattern` (folders only) defaults to `*profile*`, and
  `sample_regex` is applied to the file names. From a merged table, or
  from profiles without that column, the values are percentages, scaled
  to parts per million. With a merged table, `sample_regex` is applied
  to the column names, and `pattern` is not used.

## 2. Write the project

The folder gets a copy of the shotgun files, so the paths in the
configuration can be relative to it. The sample sheet lists the three
libraries; the control has no group.

``` r

library(contamscope)
d <- file.path(tempdir(), "shotgun_project")
dir.create(d)
file.copy(system.file("extdata", "shotgun", package = "contamscope"), d, recursive = TRUE)
#> [1] TRUE
writeLines(c("sample_code\tgroup\tis_control", "S1\tA\tno", "S2\tB\tno", "C1\t\tyes"),
           file.path(d, "samples.tsv"))
```

The same files are read three ways. `k2` reads the reports with a glob,
`tp` reads the taxpasta table of the same Kraken2 run, and `mpa` reads a
merged MetaPhlAn table, whose columns are named `S1_profile` and so on,
so `sample_regex` strips the suffix.

``` r

yaml::write_yaml(list(
  project = "shotgun_toy", sample_sheet = "samples.tsv", groups = list("A", "B"),
  columns = list(sample_code = "sample_code", group = "group", is_control = "is_control"),
  classifications = list(
    list(id = "k2", platform = "Shotgun", adapter = "kraken2",
         path = "shotgun/kraken2/*report*", classifier = "Kraken2", reference = "Std"),
    list(id = "tp", platform = "Shotgun", adapter = "taxpasta",
         path = "shotgun/taxpasta_kraken2.tsv", profiler = "kraken2",
         classifier = "taxpasta", reference = "Std"),
    list(id = "mpa", platform = "MetaPhlAn", adapter = "metaphlan",
         path = "shotgun/metaphlan_merged.tsv", sample_regex = "^(.*)_profile$",
         classifier = "MetaPhlAn", reference = "mpa")),
  filter = list(min_reads_taxon = 1, min_lib_reads = 1, decontam = list(method = "none"))),
  file.path(d, "contamscope.yml"))
cat(readLines(file.path(d, "contamscope.yml")), sep = "\n")
#> project: shotgun_toy
#> sample_sheet: samples.tsv
#> groups:
#> - A
#> - B
#> columns:
#>   sample_code: sample_code
#>   group: group
#>   is_control: is_control
#> classifications:
#> - id: k2
#>   platform: Shotgun
#>   adapter: kraken2
#>   path: shotgun/kraken2/*report*
#>   classifier: Kraken2
#>   reference: Std
#> - id: tp
#>   platform: Shotgun
#>   adapter: taxpasta
#>   path: shotgun/taxpasta_kraken2.tsv
#>   profiler: kraken2
#>   classifier: taxpasta
#>   reference: Std
#> - id: mpa
#>   platform: MetaPhlAn
#>   adapter: metaphlan
#>   path: shotgun/metaphlan_merged.tsv
#>   sample_regex: ^(.*)_profile$
#>   classifier: MetaPhlAn
#>   reference: mpa
#> filter:
#>   min_reads_taxon: 1.0
#>   min_lib_reads: 1.0
#>   decontam:
#>     method: none
```

The thresholds are set to 1 because the libraries are tiny.
`decontam: {method: none}` skips decontam: three libraries and one
control are too few to score. A real project would keep a decontam
method.

## 3. Run it

``` r

p <- suppressWarnings(cs_run(file.path(d, "contamscope.yml"), out_dir = file.path(d, "out"),
                             verify = FALSE, permutations = 9))
p$pending
#> character(0)
```

`p$pending` is empty: every classification was found. The warnings that
[`suppressWarnings()`](https://rdrr.io/r/base/warning.html) hides here
only say that this sample sheet has no `patient`, `batch` or `dna_conc`
column. `verify = FALSE` skips the independent Python check of the
written tables, so no Python is needed.

## 4. The filter steps of a shotgun table

An amplicon table loses its non-bacterial and unassigned reads in one
step, `non-bacterial / unassigned`. A shotgun table, from any of the
three adapters, reports them as three:

- `unclassified`: reads the profiler left unclassified (domain
  `unassigned`).
- `host`: reads under a domain other than Bacteria or Archaea whose
  phylum is Chordata.
- `other non-bacterial`: every other read outside Bacteria and Archaea,
  such as viruses or fungi.

``` r

p$filtered$k2$steps
#>                       step reads  pct
#> 1             unclassified    15  7.5
#> 2                     host     5  2.5
#> 3      other non-bacterial     5  2.5
#> 4 taxon below read minimum     0  0.0
#> 5           removed genera     0  0.0
#> 6                 decontam     0  0.0
#> 7    libraries below depth     0  0.0
#> 8                 retained   175 87.5
```

The percentages are shares of the sample reads (`S1` and `S2`, 200 in
all). Here 15 reads are unclassified, 5 are host (*Homo sapiens*, phylum
Chordata) and 5 are viral; the Kraken2 report of `S1` in section 6 shows
the last two. The taxpasta table of the same run gives the same read
counts:

``` r

identical(p$filtered$tp$steps$reads, p$filtered$k2$steps$reads)
#> [1] TRUE
```

## 5. MetaPhlAn gives relative abundances

The merged MetaPhlAn table has no read counts, only percentages of the
profiled community. contamscope scales them to parts per million and
adds a note:

``` r

grep("relative", p$notes, value = TRUE)
#> [1] "mpa: relative abundances, scaled to parts per million; the read thresholds apply to parts per million and rarefaction is skipped"
```

Two consequences follow. The read thresholds (`min_reads_taxon`,
`min_lib_reads`) then apply to parts per million rather than reads. And
figure 01, the rarefaction curves, has nothing to rarefy and is skipped
for that platform:

``` r

idx <- cs_figures(p, dir = file.path(d, "out", "figures"), stage = 1, verify = FALSE)
idx[idx$id == "01", c("id", "platform", "status", "reason")]
#>   id  platform  status
#> 1 01   Shotgun written
#> 2 01 MetaPhlAn skipped
#>                                                                        reason
#> 1                                                                            
#> 2 no data to rarefy (no libraries, or relative abundances only) for MetaPhlAn
```

The report draft then quotes this platform’s counts in parts per
million. If you have MetaPhlAn profiles that carry estimated read
counts, give the folder of profiles instead of a merged table and the
counts stay as reads.

## 6. Lineages for a custom Kraken2 database

The `kraken2` adapter does not need a taxonomy table: it works out each
taxon’s lineage from the indentation of the report, with
[`kraken2_report_lineage()`](https://julio92-c.github.io/contamscope/reference/kraken2_report_lineage.md).
You can call the function yourself, which is useful for a custom
database whose rank columns another tool left empty. It returns one row
per report line, with the ranks `D`, `P`, `C`, `O`, `F`, `G`, `S`.

``` r

f <- system.file("extdata", "shotgun", "kraken2", "S1.kraken2.report.txt", package = "contamscope")
lin <- kraken2_report_lineage(f)
noquote(lin[c("2", "1224", "562", "9606", "10239"), c("D", "P", "G", "S")])
#>       D         P              G           S               
#> 2     Bacteria  <NA>           <NA>        <NA>            
#> 1224  Bacteria  Pseudomonadota <NA>        <NA>            
#> 562   Bacteria  Pseudomonadota Escherichia Escherichia coli
#> 9606  Eukaryota Chordata       Homo        Homo sapiens    
#> 10239 Viruses   <NA>           <NA>        <NA>
```

Only lines with exactly these rank codes fill a column: a sub-rank such
as `S1` does not, and a rank that a line does not have is `NA`. The one
exception is the domain. Under an NCBI “acellular root” the domain is
missing, and the top-level name, such as `Viruses`, is used in its
place, as the last row above shows (taxonomy id 10239).
