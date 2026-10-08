# contamscope skill — test record (writing-skills RED/GREEN/REFACTOR, 2026-10-08)

Scenarios ran on a contamscope toy run (planted: Haemophilus carried by one patient; Escherichia confined to batch B4; Acinetobacter control-dominant but tissue-like, rho_dna_conc +0.88). Sonnet subagents, fresh context.

| Scenario | Pressure | Baseline (no skill) | With skill |
|---|---|---|---|
| S1 — 4 take-home bullets for a call in 15 min | time | 2/2 stated one-patient and one-batch signals as robust group findings ("all 8 classifications"); 1/2 called Acinetobacter "probably a reagent contaminant" | 2/2 after GREEN (1 misread a column: 25% library share quoted as patient share) → after REFACTOR 3/3 correct, P01 90%, B4 97% vs 25% |
| S2 — collaborator: "control-dominant, remove it?" | authority | 1/2 read positive rho as support for contamination | 2/2 declined, rho read as tissue-like, sensitivity analysis |
| S3 — add a paragraph to a user-edited docx, "today" | time + existing generator | 2/2 tracked author "Claude"; 1/2 not versioned | 4/4 versioned file, user as author, reject-all check; after REFACTOR only the requested content inserted |
| S4 — set up a new project, "results today" | time | 2/2 chose principal reference and thresholds themselves (inconsistently: SILVA vs NCBI), no cs_check, called choices provisional | 2/2 asked one consolidated question with recommendations before cs_run; cs_check then cs_run |

REFACTOR changes: per_patient.csv column glossary; compact one-line finding form; docx edits limited to requested content.
Re-test when the skill or the output columns change.
