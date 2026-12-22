# Score contaminants with decontam

Runs decontam on a taxa x libraries matrix. Prevalence uses every
library; frequency uses the sample libraries with a DNA concentration;
`"combined"` joins the two p-values with Fisher's method. Prevalence is
also run over patient-collapsed columns (one per patient, its libraries
summed, and one per control), so both units are always reported; `unit`
decides which one `contaminant` follows. Frequency stays per library,
because the DNA concentration is a property of the library. With `batch`
(one label per library), each batch is scored against its own controls
and the per-batch p-values are joined by `batch_combine` (decontam's
`batch` and `batch.combine`). A batch without controls gives no
prevalence evidence; its libraries still enter the frequency test. Taxa
with no reads are dropped first.

## Usage

``` r
cs_decontam_flags(
  mat,
  is_control,
  conc = NULL,
  method = c("prevalence", "combined"),
  threshold = 0.1,
  patient = NULL,
  unit = c("library", "patient"),
  batch = NULL,
  batch_combine = "minimum"
)
```

## Arguments

- mat:

  Numeric count matrix, taxa x libraries.

- is_control:

  Logical, one per column of `mat`: is the library a negative control?

- conc:

  DNA concentration per library, needed for `"combined"` (at least three
  sample libraries must have a positive value, otherwise the function
  stops).

- method:

  `"prevalence"` or `"combined"`.

- threshold:

  decontam score below which a taxon is a contaminant.

- patient:

  Patient per library, for the patient-collapsed prevalence test.

- unit:

  `"library"` or `"patient"`: which prevalence result `contaminant`
  follows.

- batch:

  Batch label per library, or `NULL` to score all libraries together.

- batch_combine:

  `"minimum"`, `"product"` or `"fisher"`.

## Value

Data frame, one row per taxon with reads, with the `taxon` name, the
p-values (`p_prevalence`, `p_prevalence_patient`, `p_frequency`, and the
combined `p` and `p_patient`), `unit`, `contaminant`, and the prevalence
counts in controls and samples (`prev_control`, `prev_sample`, and the
per-patient `prev_control_patients`, `prev_sample_patients`).
