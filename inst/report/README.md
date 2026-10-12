# contamscope report tools

## Tracked-change rounds

Once you have edited a report it is never regenerated. Each later change is a tracked change under your name,
in a new versioned file.

```
cd inst/report
uv run contamscope-round path/report_round8.docx path/round9_edits.yml
```

Writes `report_round9.docx` and `report_round9_log.md` next to the input. The output name is the input's
`_roundN` raised to `_roundN+1`, or `_round2` appended when there is no `_roundN`; `--out path.docx` chooses
another name (its directory must exist). The log `<output>_log.md` always sits next to the output. The input is
never modified, and an existing output (or an output equal to the input) is refused. Exit code 0: all
checks passed; 1: a check failed (the file is kept for inspection);
2: nothing written (problems listed).

### Edits file

```yaml
author: Julio Cesar Ortega Cambara      # required; never "Claude"
date: 2026-10-09T12:00:00Z              # optional (default now, UTC); must be new to the document
edits:
  - replace: {in: "Tissue signal versus control", old: "more abundant", new: "a larger share", nth: 1}
  - insert: {in: "as B, applied to both", after: "current references", text: "; combined test"}
  - paragraph_after: {anchor: "The curves flatten", text: "**Lead.** *Escherichia* ...", colour: red}
  - delete_paragraph: {in: "redundant bullet"}
  - recolour: {in: "Biological interpretation", colour: red}            # optional text:, nth:
  - cell: {table: "Table 6", row: "Strategy C", column: "Note", text: " (combined)"}  # column: header or number
  - figure: {caption: "Figure 3", new: figures/fig3_v2.png}             # untracked swap, listed in the log
```

`in` / `anchor` / `table` / `caption` must match one paragraph; `old` / `after` / `text` must occur once in it
unless `nth` is given (counted from 1; a numeric `column` also counts from 1). `*italic*` and `**bold**` work in
new text, and `\*` gives a literal asterisk (in unquoted or single-quoted YAML text write `\*`; inside double
quotes write `\\*`, because YAML rejects `\*` there); `colour` is red, black, blue, green
or RRGGBB. Edits are applied in file order on a copy of the document; each edit's snippets are matched against the
text as the earlier edits left it, so a second edit to the same paragraph needs an `in` snippet the first did not
change. If any edit fails, every problem is listed and no file is written.

### Checks

reject-ours (rejecting this round's revisions gives back the input text), reject-all, author (every new revision
is yours; other authors' text is untouched), structure, pandoc (reject-all cross-check, when installed) and Word
(opens the file, on Windows with Word; `--no-word` skips it).

### Tests

```
cd inst/report
uv run pytest -q
```
