# contamscope report, part 3b: figures

**Date:** 2026-10-12
**Parent spec:** `2026-10-07-contamscope-design.md`, §5 ("Figures")
**Order within part 3:** 3a rounds → 3b figures (this spec) → 3c first docx draft.
**Delivery:** one spec, two plans: stage 1 (core figures 01–07), then stage 2 (figures 08–13).

## 1. Purpose

The LUSC report figures were made by project-specific scripts with fixed groups, four fixed classifications,
hard-coded genera and the word "tissue" throughout. This sub-project gives contamscope figure functions that work
on any project the engine can run, with the same conventions: panels per classification, one shared legend,
centred titles and one colour per taxon across every figure.

**Success criteria**
1. `cs_figures()` on the toy project writes every applicable figure, its data CSV and `figures.csv`; inapplicable
   figures are listed as skipped with a reason.
2. Every plotted number can be traced: the data CSV of figures 04, 05 and 07 matches an independent pandas
   recomputation from the engine's CSVs.
3. No figure text contains "tissue" or "control" unless the project's `labels` say so.
4. LUSC acceptance (local, outside the repo): the stage's figures, rendered from the LUSC project, are signed off
   by the user against the round-8 report figures.

**Out of scope:** Venn, Sankey, networks, variance-explained and phylum/class supplements (they stay LUSC-only);
figure placement and captions in the docx (3c).

## 2. Entry point and outputs

```r
cs_figures(project, dir = file.path(<out_dir>, "figures"), stage = 1:2)
```

Runs after `cs_run()` on the returned project object. It writes, in `dir`:

- `<nn>_<name>_<platform>.png` (300 dpi, white background); a figure that is not per platform has no platform
  suffix; a fifth or later classification continues in `..._p2.png`;
- `<same stem>_data.csv`: one row per plotted mark (bar segment, point, tile), with `platform`, `classification`
  and `panel` (A, B, …) columns;
- `palette.csv`: taxon, rank, colour, source (`pinned` or `auto`);
- `figures.csv`: one row per figure: `id`, `stage`, `file`, `data_file`, `title`, `caption` (a one-line skeleton
  using the project's labels), `status` (`written` or `skipped`), `reason`.

It returns the `figures.csv` data frame invisibly. Platform names in file names are made file-safe (`V3/V4` →
`V3V4`).

## 3. Code layout

| File | Contents |
|---|---|
| `R/fig_common.R` | `cs_palette()`, theme (centred titles, italic taxon labels), labels lookup, panel assembly, saving, `figures.csv` rows |
| `R/fig_<name>.R` | one file per figure type: `.fig_<name>_data(project, id)` returns a data frame (pure, no plotting); `.fig_<name>_plot(data, pal, labs)` returns a ggplot |
| `R/figures.R` | `cs_figures()`: loops platforms, classifications and stages; applies skip conditions |

Panel assembly: a platform's classifications in config order (principal first), labelled A, B, C, D;
1 → single panel, 2 → 1×2, 3–4 → 2×2, more than 4 → further files of up to 4. The legend is collected above the
panels (patchwork `guides = "collect"`).

New Imports: `ggplot2`, `patchwork`. The heatmap and UpSet plot are drawn with ggplot (no pheatmap or UpSetR).

## 4. Config additions (all optional)

```yaml
labels:                         # words used in every figure title, axis, legend and caption
  sample: sample                # e.g. tissue, BAL, stool
  samples: samples              # e.g. tissue libraries
  control: control              # e.g. negative control
  controls: controls            # e.g. negative controls
palette: {}                     # pinned taxon colours, e.g. {Streptococcus: "#1F77B4"}
group_colours: {}               # e.g. {Normal: "#4DAF4A", Cancer: "#E41A1C"}
```

`cs_config()` fills the defaults shown and stops on unknown `labels` keys, colours that are not `#RRGGBB` and
`group_colours` names that are not in `groups`. Data CSV columns stay generic (`sample`, `control`), whatever the
labels.

## 5. Palette

`cs_palette(project)` builds one taxon → colour map per project:

- genera are put in one order: first the genera in any group's or comparison set's top N (any classification), by mean relative
  abundance across the analysis (non-control) libraries averaged over every classification of every platform; then
  the top N genera of the controls (by mean share in the control libraries) not already listed; then every other
  genus; ties broken alphabetically. This way the dominant control genera get their own colours in figure 02;
- pinned colours from `palette` are taken first; the remaining genera take colours in that order from a fixed
  fixed list: the first 20 from colour-blind-safe sets (Okabe-Ito, Paul Tol muted and light), positions 21-40 from a
  second fixed set of Paul Tol vibrant, dark, pale and high-contrast colours; genera beyond 40 share one grey;
  "Other" is a light grey;
- species (when a species rank exists) get their own ranked map in the same way, the species shown in figure 11 first;
- group colours: `group_colours`, else a fixed default set in group order.

The same genus therefore has the same colour in every figure and on every platform.

## 6. Figures

Per platform, panels per classification, unless stated. A figure whose condition fails is skipped with the reason
in `figures.csv`. `{sample}`, `{samples}`, `{control}`, `{controls}` are the configured labels.

**Stage 1**

| id | Figure | Plot | Data |
|---|---|---|---|
| 01 | Rarefaction | genus richness against depth, one line per {sample} library, coloured by group | filtered tables, `vegan::rarefy` at fixed steps up to each library's depth |
| 02 | {controls} composition | stacked genus bars, one bar per {control}; x label = code and reads; control types in the caption | {control} libraries, top N + Other |
| 03 | {control} vs {sample} prevalence | paired horizontal bars (prevalence %, reads) for genera found in the {controls}; decontam-flagged genera marked | filtered tables, decontam classes |
| 04 | Reads removed | one panel per platform: one stacked bar per classification over the filter steps, summing to 100% of {samples} reads | filter steps |
| 05 | Top N per group | stacked mean relative abundance per group, top N + Other | top genera, genus by group |
| 06 | Continuum stream | per-library composition ordered by group; taxa = union of each group's top N | filtered tables |
| 07 | Core heatmap | core genera × groups, mean %, log10 colour scale, full group names | core |

**Stage 2**

| id | Figure | Plot | Condition |
|---|---|---|---|
| 08 | Beneath the dominant | bubble chart of ranks N+1 to 2N per group; {sample}-enriched genera in bold | always |
| 09 | UpSet | genus-set intersections across groups | always |
| 10 | Comparison panels | top-N bars per comparison level, with matched Normal when configured | `comparisons` not empty |
| 11 | Species within genus | species split of the top genera | a species rank exists |
| 12 | Cross-platform | one figure for the project: genus shares on one platform against another, and per-patient dissimilarity | at least two platforms with shared samples |
| 13 | Reference share | per pair of references on one platform: share of reads in genera found by both against by one only | two references on the same platform |

Taxon names are italic. Figures 02, 05, 06, 10 and 11 take their colours from `cs_palette()`; a taxon beyond the 40
palette colours borrows, in that figure only, a colour no other taxon of the figure uses; if none is left, they share
one grey legend key ("Rarer genera" / "Rarer species"). Figure 08 colours bubbles by
abundance (log10 scale), as the LUSC figure did.

## 7. Testing

testthat, on the package's toy dataset (no patient data):

- **Data:** each `.fig_<name>_data` checked against the engine's tables (e.g. 04 sums to 100% per classification;
  05 group means equal the top-genera table; 07 equals the core table; 01 end points equal observed richness).
- **Plots:** `ggplot_build` checks of panels and layers; fill colours equal `cs_palette()`; italic taxon labels;
  configured labels appear, and "tissue"/"control" do not when labels are customised.
- **Palette:** stable order; pinned colours win; same colour across platforms.
- **Layout:** 1, 2, 4 and 5 classifications give single, 1×2, 2×2, and 2×2 plus `_p2`.
- **Skips:** no species rank, one platform, no comparisons → skipped with a reason.
- **End to end:** `cs_figures()` writes every PNG, data CSV and `figures.csv`; PNGs are non-empty.
- No image-snapshot tests.

**Independent verification:** `inst/verify/verify_figures.py` (pandas, no shared code) recomputes figures 04, 05 and
07 from the engine's CSVs (`filter_steps.csv`, `genus_by_group.csv`, `core.csv`) and compares them with the data
CSVs. `cs_figures(verify = TRUE)` runs it when the project has an output folder from `cs_run()`; results go to
`figures/verify_figures.csv` and `figures/verify_figures_log.txt`, and one line to `run_log.txt`.

**LUSC acceptance (local):** run `cs_figures()` on the LUSC project; cross-check 04, 05 and 07 against the verified
LUSC numbers; build a local contact sheet pairing the new figures with the round-8 report figures for the user's
sign-off. Stage 1 and stage 2 are each signed off this way.
