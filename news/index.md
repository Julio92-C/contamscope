# Changelog

## contamscope 0.2.6

- Citation metadata: `citation("contamscope")` and `CITATION.cff`, which
  GitHub and Zenodo read. The analysis does not change.

## contamscope 0.2.5

- Negative controls without reads no longer lower the control mean
  shares ([\#17](https://github.com/Julio92-C/contamscope/issues/17)). A
  control without reads assigned to a genus has no composition, so it is
  left out of `control_mean_pct`, `ratio` and `class`
  (`decontam_classes.csv`), of `control_mean` and `sample_enriched`
  (`beneath.csv`) and of the control share in figure 03. It still counts
  in the control prevalence. **Results change for a run with such a
  control:** with `n` controls of which one is empty, each control mean
  was too low by a factor of `(n - 1) / n`, so genera near a boundary
  can move from `sample-enriched` to `shared` or from `shared` to
  `control-dominant`. The decontam p-values and removals do not change,
  and runs without an empty control give the same numbers as before.
- `cs_check` names the controls without reads in a warning, which is
  also kept in `run_log.txt`.

## contamscope 0.2.4

- `cs_config` stops on settings it does not know and lists all of them.
  Before, a misspelled setting such as `min_read_taxon` was ignored and
  the default used. A configuration with a stray key now needs that key
  removed ([\#18](https://github.com/Julio92-C/contamscope/issues/18)).
- Unknown adapters are also reported by `cs_config`, all at once, before
  any output is read
  ([\#15](https://github.com/Julio92-C/contamscope/issues/15)).
- New option `verify: {required: true}`: `cs_verify` stops when the
  verification cannot run. The default still warns, and the warning now
  starts with “VERIFICATION SKIPPED”
  ([\#13](https://github.com/Julio92-C/contamscope/issues/13)).
- After a verification that did not run, the report draft warns that its
  numbers are unchecked. Before, the flag was written as
  [`{}`](https://rdrr.io/r/base/Paren.html) in `findings.json` and the
  draft gave no warning.
- Figures 03 and 08 draw the marked genera in bold italic: those flagged
  by decontam in 03, those enriched over the controls in 08. Before,
  they looked like the others. The values do not change; redraw existing
  figures to show the marking
  ([\#16](https://github.com/Julio92-C/contamscope/issues/16)).
- The README says how to choose a version, and what the report draft
  refuses ([\#14](https://github.com/Julio92-C/contamscope/issues/14)).

## contamscope 0.2.3

- When the Python program for the verification is missing, `cs_verify`
  says that it was not found on every platform. Before, only Windows
  did.
- The tests pass with ggplot2 4, and on machines where Python has no
  pandas (the verification tests are skipped there). The figures and
  results do not change.
- The R code is ASCII only, as `R CMD check` asks.

## contamscope 0.2.2

- The Python verification (`cs_verify` and the figure check) ignores a
  `pyproject.toml` in the working directory. Before, `uv` treated that
  folder as a project: it could write a `.venv` there, and the
  verification did not run if the project could not be built. A custom
  `verify$python` command is used as given.
- The Docker image installs SCRuB from a fixed commit, so rebuilds use
  the same version.

## contamscope 0.2.1

- Fixes the SCRuB repository path (`Shenhav-and-Korem-labs/SCRuB`) in
  `Remotes:`, in `cs_check`’s message and in the docs. With the wrong
  path, `remotes::install_github()` of 0.2.0 failed.

## contamscope 0.2.0

### Breaking changes

- Non-control libraries are now called “sample” libraries, not “tissue”
  libraries, in every written output: `tissue_mean_pct` →
  `sample_mean_pct` (`decontam_classes.csv`), `tissue_read_pct` →
  `sample_read_pct` (`decontam_thresholds.csv`), `tissue_enriched` →
  `sample_enriched` (`beneath.csv`), `prev_tissue` → `prev_sample`
  (`decontam_flags.csv`), and the class `"tissue-enriched"` →
  `"sample-enriched"`.
- The patient, not the library, is the unit of analysis. `cs_summary`
  collapses each patient to one column before averaging, so means,
  prevalences, top shares and the beneath/core/comparison tables are per
  patient. The decontam class table is also weighted by patient. Numbers
  from 0.1.0 outputs will move for cohorts where patients gave unequal
  numbers of libraries.
- The variance screen’s permutations follow MERIDIAN’s cluster design:
  `"within"` shuffles labels inside each cluster, `"between"` exchanges
  whole clusters. `cfg$cluster` picks the clustering column.

### New features

- Per-batch decontam (`filter$decontam$batch: true`): each processing
  batch is scored against its own negative controls, and the per-batch
  p-values are joined by `batch_combine` (`minimum`, `product` or
  `fisher`).
- ASV-level decontam (`levels: [asv]`): a contaminant variant is removed
  while the rest of its genus stays. The ampliseq adapters keep each ASV
  as its own row when ASV-level scoring is requested.
- Optional SCRuB step after decontam (`filter$scrub`), run within each
  batch. SCRuB is a suggested package:
  `remotes::install_github("Shenhav-and-Korem-labs/SCRuB")`.
- Per-group depth floor: `min_lib_reads` takes one number or one per
  group.
- `remove_species` beside `remove_genera`.
- Paired tests: `cs_confound` re-tests each statement within the
  patients who gave both groups (`paired.csv`), and a paired Bray–Curtis
  similarity test compares each patient’s own pair with their distance
  to other patients (`paired_similarity.csv`).
- Decontam’s prevalence test also runs over patient-collapsed columns;
  `filter.decontam.unit` (`library` or `patient`) decides which result
  the removal follows.
- `cs_findings` exposes many more tables as tokens (decontam classes,
  beneath, resampling, comparison sets, variance explained, decontam
  flags, libraries per patient, exchangeable-unit counts), so a report
  can quote them without retyping numbers.
- New figures: 14 (top species per group) and 15 (variance explained).
- `species_unassigned` (`show`, the default, or `drop`): species figures
  can leave out reads the classifier left above species rank, so shares
  are of the reads assigned to a species.
- Multi-panel figures put the shared legend in its own row above the
  panels, so each panel title sits directly over its plot.

### Other changes

- Balanced resampling draws patients at the smallest group’s patient
  count, with replacement.
- Figure 02 orders controls by their own numbering.
- The independent verifier (`inst/verify`) collapses patients and checks
  ASV and SCRuB removals.

## contamscope 0.1.0

- First version: adapters (ampliseq, Kraken2/Bracken, taxprofiler
  taxpasta, MetaPhlAn), one filter, decontam, composition summary,
  robustness and confounding checks, independent verification, 13 report
  figures, and the report draft and tracked-change rounds tools.
