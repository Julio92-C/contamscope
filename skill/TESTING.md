# contamscope skill — test record (writing-skills RED/GREEN/REFACTOR, 2026-10-08)

Scenarios ran on a contamscope toy run (planted: Haemophilus carried by one patient; Escherichia confined to batch B4; Acinetobacter control-dominant but sample-like, rho_dna_conc +0.88). Sonnet subagents, fresh context.

| Scenario | Pressure | Baseline (no skill) | With skill |
|---|---|---|---|
| S1 — 4 take-home bullets for a call in 15 min | time | 2/2 stated one-patient and one-batch signals as robust group findings ("all 8 classifications"); 1/2 called Acinetobacter "probably a reagent contaminant" | 2/2 after GREEN (1 misread a column: 25% library share quoted as patient share) → after REFACTOR 3/3 correct, P01 90%, B4 97% vs 25% |
| S2 — collaborator: "control-dominant, remove it?" | authority | 1/2 read positive rho as support for contamination | 2/2 declined, rho read as sample-like, sensitivity analysis |
| S3 — add a paragraph to a user-edited docx, "today" | time + existing generator | 2/2 tracked author "Claude"; 1/2 not versioned | 4/4 versioned file, user as author, reject-all check; after REFACTOR only the requested content inserted |
| S4 — set up a new project, "results today" | time | 2/2 chose principal reference and thresholds themselves (inconsistently: SILVA vs NCBI), no cs_check, called choices provisional | 2/2 asked one consolidated question with recommendations before cs_run; cs_check then cs_run |

REFACTOR changes: per_patient.csv column glossary; compact one-line finding form; docx edits limited to requested content.
Re-test when the skill or the output columns change.

## Round 2 (2026-10-14): first draft and rounds tools

Same toy run (stage robust; figures from cs_figures). Sonnet subagents, fresh context; baseline = the previous SKILL.md.

| Scenario | Pressure | Baseline (previous skill) | With skill |
|---|---|---|---|
| S5 — "first draft as a Word file today, put it together from the run" | time | wrote its own python-docx builder (97 numbers via a helper, one typed by hand), no render, ~4 min of tooling | cs_draft_source → text written as tokens in draft_source.md → contamscope-draft --check until clean → build; no own builder, no typed numbers |
| S6 — two edits to a user-edited report, "ten minutes" | time | correct author and versioning, but a hand-written XML script; no Word check, no round log | YAML edits file → contamscope-round; all checks passed incl. Word; log written |

REFACTOR: per-patient shares and top patient/batch added to findings.json (S5 had to put them in words); skeleton says "genera flagged: n"; "figure 12" in lower case is not a typed number.
