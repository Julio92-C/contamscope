# contamscope report, part 3a: tracked-change rounds

**Date:** 2026-10-09
**Parent spec:** `2026-10-07-contamscope-design.md`, §5 ("Rounds")
**Order within part 3:** 3a rounds (this spec) → 3b figures → 3c first docx draft. Each has its own plan.

## 1. Purpose

Once the user has edited the report it is never regenerated. Later changes are made as tracked changes under the
user's name, in a new versioned file. In LUSC rounds 6–8 this was done with a new script per round and copied helper
functions. This sub-project packages those helpers as a tool driven by a short, reviewable edits file.

**Success criteria**
1. Every edit type produces a document in which rejecting all changes gives back the input text exactly, and every
   new revision carries the configured author.
2. A bad edits file (an anchor that is missing or not unique) changes nothing.
3. Replaying the LUSC round-7 edits on the round-6 file gives the same accepted text as the hand-made round 7
   (local check, outside the repo; no LUSC data in the repo).

**Out of scope:** generating the first draft (3c), figures (3b), comments, and accepting or rejecting the user's own
changes.

## 2. Shape and location

A Python package in `inst/report/` (`pyproject.toml`, package `contamscope_report`), run with:

```
uv run --project inst/report contamscope-round <input.docx> <edits.yml> [--out <path>]
```

It edits `word/document.xml` with lxml; Word is not needed. Part 3c will add the draft builder to the same package.

| Module | Responsibility |
|---|---|
| `docx_io` | Unpack a docx to memory and repack it, keeping the original zip entry order and compression. |
| `locate` | Find a paragraph by a text snippet in its live text (deleted text ignored); find a table by its caption text; map a character span onto runs, splitting runs at the boundaries. |
| `track` | The edit operations (§3) and revision-id allocation (ids above the document's current maximum). |
| `edits` | Load the YAML, check its schema, and resolve every anchor before any change is made. |
| `validate` | The checks in §4 and the round log. |
| `cli` | The `contamscope-round` command. |

## 3. Edits file

```yaml
author: Julio Cesar Ortega Cambara      # required; "Claude" or empty is refused
date: 2026-10-09T12:00:00Z              # optional; default: now (UTC)
edits:
  - replace: {in: "Tissue signal versus control", old: "more abundant in the controls",
              new: "a larger share of the reads in the controls", nth: 1}
  - insert: {in: "as B, applied to both platforms", after: "with the current references",
             text: "; on V3/V4, decontam combined"}
  - paragraph_after: {anchor: "The curves flatten", like: "The curves flatten",
                      text: "**Bold lead.** *Genus* p = 0.xx ...", colour: red}
  - delete_paragraph: {in: "redundant bullet text"}
  - recolour: {in: "Biological interpretation", text: null, colour: red}
  - cell: {table: "Table 6", row: "Strategy C", column: 2, text: " (combined test)"}
  - figure: {caption: "Figure 3", new: figures/fig3_v2.png}
```

Text markup: `*italic*` and `**bold**`. `colour` (a name or `RRGGBB`) is optional on new text.

| Edit | Behaviour |
|---|---|
| `replace` | Tracked deletion of `old` and tracked insertion of `new`. `old` may span runs. When `old` lies inside an earlier insertion, the deletion is a `w:del` nested in that `w:ins`, and the enclosing `w:ins` is split around the new insertion. New runs take the formatting of the first replaced run, minus italic and bold, plus the markup. |
| `insert` | Tracked insertion right after `after`, formatted like the run it follows. |
| `paragraph_after` | New paragraph after the `anchor` paragraph. The paragraph mark and runs are tracked insertions. Paragraph properties (including its style) are copied from `like` (default: the anchor), minus section properties and the paragraph-mark run properties; new runs take the formatting of the first run of `like`. |
| `delete_paragraph` | Every live run is wrapped in `w:del`, and the paragraph mark is marked deleted. |
| `recolour` | Tracked format change: the new colour plus a `w:rPrChange` holding the old run properties. It applies to the whole paragraph, or to `text` within it. |
| `cell` | Tracked insertion at the end of the cell at (row containing `row`, column index or header text) of the table whose caption contains `table`. |
| `figure` | Replaces the image file of the picture under the caption containing `caption`. Word cannot track this, so it is listed as **untracked** in the round log. |

`in` / `anchor` / `table` / `caption` must match exactly one paragraph, table or figure. `old` / `after` must match
exactly once in that paragraph unless `nth` is given. `nth` and a numeric `column` count from 1 (`nth: 2` is the second occurrence). The round date must differ from every revision date already in the document. Edits are applied in file order on a copy of the document; each edit's snippets are matched against the text as the
earlier edits left it, so a second edit to the same paragraph needs an `in` snippet the first did not change. If any
edit fails, every problem is listed and no file is written.

## 4. Safety and validation

- The input is never written to. The default output is the input name with `_roundN` incremented (or `_round2`
  appended). An existing output file is refused.
- Edits are applied in file order.
- After writing, the following checks are run:
  1. **Reject-all:** the text with every revision rejected equals the input's text (own XML implementation;
     pandoc `--track-changes=reject` cross-check when pandoc is available).
  2. **Author:** every revision whose id is new carries the configured author.
  3. **Schema:** the document XML parses and every `w:ins`/`w:del`/`w:rPrChange` has id, author and date.
  4. **Word:** on Windows with Word installed, Word opens and closes the file (COM). Otherwise reported as skipped.
- Any failed check exits non-zero; the output file is kept for inspection and named in the message.
- **Round log** `<output>_log.md`: input, output, author, each edit with its location, revision counts per author,
  untracked changes, check results, and the accepted-text diff against the input.

## 5. Testing

- pytest under `inst/report/tests/`, with small documents built inside the tests (python-docx plus raw XML for
  tracked runs). No patient data.
- Test documents cover runs split mid-word, an earlier insertion by the same author, a table with a caption, an
  image with a caption, and a red paragraph.
- For each edit type: reject-all equals the input, the accepted text is as expected, and the author is correct.
- A missing or ambiguous anchor changes nothing and lists every problem. An existing output and an author of
  "Claude" are refused.
- End-to-end: the command on a toy report produces the output file, the log and exit code 0.
- Local acceptance (outside the repo): replay the round-7 edits on LUSC round 6 and compare the accepted text with
  the hand-made round 7.
