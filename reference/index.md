# Package index

## Run an analysis

- [`cs_init()`](https://julio92-c.github.io/contamscope/reference/cs_init.md)
  : Write a template configuration
- [`cs_run()`](https://julio92-c.github.io/contamscope/reference/cs_run.md)
  : Run the whole analysis
- [`cs_config()`](https://julio92-c.github.io/contamscope/reference/cs_config.md)
  : Read and validate a contamscope configuration
- [`cs_figures()`](https://julio92-c.github.io/contamscope/reference/cs_figures.md)
  : Draw the report figures
- [`cs_draft_source()`](https://julio92-c.github.io/contamscope/reference/cs_draft_source.md)
  : Write the report skeleton

## Steps of cs_run()

- [`cs_read()`](https://julio92-c.github.io/contamscope/reference/cs_read.md)
  : Read every classification of a project
- [`cs_check()`](https://julio92-c.github.io/contamscope/reference/cs_check.md)
  : Check a project before analysis
- [`cs_filter()`](https://julio92-c.github.io/contamscope/reference/cs_filter.md)
  : Apply the filter
- [`cs_decontam()`](https://julio92-c.github.io/contamscope/reference/cs_decontam.md)
  : Assess the negative controls
- [`cs_summary()`](https://julio92-c.github.io/contamscope/reference/cs_summary.md)
  : Summarise composition per group
- [`cs_robust()`](https://julio92-c.github.io/contamscope/reference/cs_robust.md)
  : Check robustness across classifications
- [`cs_confound()`](https://julio92-c.github.io/contamscope/reference/cs_confound.md)
  : Screen for confounding
- [`cs_findings()`](https://julio92-c.github.io/contamscope/reference/cs_findings.md)
  : Findings as tokens
- [`cs_write()`](https://julio92-c.github.io/contamscope/reference/cs_write.md)
  : Write every output table
- [`cs_verify()`](https://julio92-c.github.io/contamscope/reference/cs_verify.md)
  : Verify the outputs independently

## Inputs

- [`cs_adapters()`](https://julio92-c.github.io/contamscope/reference/cs_adapters.md)
  : Input adapters
- [`cs_sample_sheet()`](https://julio92-c.github.io/contamscope/reference/cs_sample_sheet.md)
  : Read the sample sheet
- [`kraken2_report_lineage()`](https://julio92-c.github.io/contamscope/reference/kraken2_report_lineage.md)
  : Lineage of every taxon in a Kraken2 report
- [`cs_path()`](https://julio92-c.github.io/contamscope/reference/cs_path.md)
  : Resolve a path from the configuration

## Tables and helpers

- [`cs_table()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
  [`cs_meta()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
  [`cs_rows()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
  [`cs_cols()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
  [`cs_collapse()`](https://julio92-c.github.io/contamscope/reference/cs_table.md)
  : The standard contamscope table
- [`CS_RANKS`](https://julio92-c.github.io/contamscope/reference/CS_RANKS.md)
  : Taxonomic ranks of a contamscope lineage table
- [`cs_rank()`](https://julio92-c.github.io/contamscope/reference/cs_rank.md)
  : Counts at one rank
- [`cs_rel()`](https://julio92-c.github.io/contamscope/reference/cs_rel.md)
  : Relative abundance per library
- [`cs_decontam_flags()`](https://julio92-c.github.io/contamscope/reference/cs_decontam_flags.md)
  : Score contaminants with decontam
- [`cs_palette()`](https://julio92-c.github.io/contamscope/reference/cs_palette.md)
  : The project's colour for each taxon
