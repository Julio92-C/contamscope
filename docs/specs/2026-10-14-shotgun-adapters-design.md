# Part 4: shotgun adapters

Main spec §7. Shotgun profiler outputs enter as ordinary classifications; everything after `cs_read`
(filter, decontam, summary, figures, draft) is unchanged except the two points in §3.

## 1. Adapters

| `adapter:` | Input | Values |
|---|---|---|
| `kraken2` | per-sample Kraken2 reports (`--report`, 6 or 8 columns), or Bracken reports in the same format (`bracken -w`) | reads assigned directly to each taxon; lineage from the report's indentation |
| `taxpasta` | nf-core/taxprofiler's merged table (taxpasta, any profiler), with `--add-lineage --add-rank-lineage` | reads (or the profiler's value) per taxon id |
| `metaphlan` | a merged MetaPhlAn table (`merge_metaphlan_tables.py`), or a folder of per-sample profiles | per-sample profiles run with `-t rel_ab_w_read_stats`: estimated reads; otherwise relative abundance |

Options:
- `kraken2`: `path` (folder or glob, default pattern `*report*`), `sample_regex` (R regex whose first group is the
  library code; default: the file name up to the first dot).
- `taxpasta`: `path` (the table).
- `metaphlan`: `path` (merged table, or folder + `pattern`, default `*profile*`), `sample_regex` as for kraken2.

MetaPhlAn rows: only species rows (`s__`, not `t__`) are kept, so ranks are not counted twice; the `UNCLASSIFIED`
row becomes unassigned reads. Kraken2 and taxpasta keep every taxon with reads assigned to it directly; the
unclassified row becomes unassigned reads.

## 2. Relative abundance

A merged MetaPhlAn table or per-sample profiles without read statistics give percentages. They are scaled to parts
per million (1% = 10,000) so the engine can run, and the table is marked `units = "relative"`:
- a run note says so, and that the read thresholds (`min_reads_taxon`, `min_lib_reads`) then apply to parts per
  million;
- figure 01 (rarefaction) is skipped for that platform ("needs read counts");
- decontam's prevalence method is unaffected; the frequency (combined) method uses the DNA concentration as for
  reads.

## 3. Host and unclassified reads

For shotgun tables (every adapter above marks its table `shotgun = TRUE`) the first filter step
`non-bacterial / unassigned` is split into three steps:
- `unclassified`: reads with no domain;
- `host`: reads in phylum Chordata;
- `other non-bacterial`: everything else that is not Bacteria or Archaea (viruses, fungi, other eukaryotes).

Amplicon tables keep the single step, so existing results do not change. The independent verification and
figure 04 know both forms (`params.json` lists which classifications are shotgun).

## 4. Testing

Synthetic fixtures in `inst/extdata/shotgun/` (no real data): Kraken2 reports (6 and 8 columns, with unclassified,
human and viral reads), a Bracken report, a taxpasta table, a merged MetaPhlAn table and two per-sample profiles
with read statistics. Tests: each adapter's counts and lineage against hand-computed values; a project mixing
shotgun and amplicon classifications runs through `cs_run` with the verification passing; the split steps add
up to 100%; figure 01 is skipped for relative tables.
