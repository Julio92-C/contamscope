test_that("cs_run writes every output and a findings file whose numbers match the project", {
  out <- tempfile("csrun")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  expect_true(dir.exists(p$out_dir))
  for (f in c("filter_steps.csv", "decontam_thresholds.csv", "decontam_classes.csv", "groups.csv", "genus_by_group.csv",
              "top_genera.csv", "beneath.csv", "core.csv", "intersections.csv", "resampling.csv", "robust_grid.csv",
              "agreement.csv", "cross_platform.csv", "variance_explained.csv", "per_patient.csv", "findings.json",
              "run_log.txt", "standard/samples.tsv", "standard/params.json", "standard/short_A_R1_counts.tsv"))
    expect_true(file.exists(file.path(p$out_dir, f)), info = f)
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  ids <- vapply(fj, `[[`, "", "id")
  v <- function(id) fj[[match(id, ids)]]$value
  expect_equal(v("short_A_R1|High|libraries"), 24)
  expect_equal(v("short_A_R1|core"), nrow(p$summary$short_A_R1$core))
  expect_true("robust|more High than Normal libraries carry > 10% Haemophilus" %in% ids)
  expect_equal(sum(unlist(lapply(fj[grepl("^short_A_R1[|]steps[|]", ids)], `[[`, "value"))), 100, tolerance = 1e-3)
})

test_that("no written output names a specimen type: column names and class values stay generic", {
  out <- tempfile("csgeneric")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  # The engine must not assume what the libraries are made of. A cohort of breath or stool has no
  # tissue, so a column called tissue_mean_pct or a class called tissue-enriched is simply wrong there.
  banned <- "tissue|biopsy|serum|plasma|swab"
  for (f in list.files(p$out_dir, pattern = "[.]csv$", recursive = TRUE)) {
    hdr <- names(utils::read.csv(file.path(p$out_dir, f), nrows = 1, check.names = FALSE))
    expect_false(any(grepl(banned, hdr, ignore.case = TRUE)), info = paste(f, paste(hdr, collapse = ",")))
  }
  cls <- utils::read.csv(file.path(p$out_dir, "decontam_classes.csv"))
  expect_setequal(unique(cls$class), c("sample-enriched", "shared", "control-dominant"))
  fj <- paste(readLines(file.path(p$out_dir, "findings.json")), collapse = " ")
  expect_false(grepl(banned, fj, ignore.case = TRUE), info = "findings.json feeds the report's number tokens")
})

test_that("the filter-step unit in findings follows the configured sample label", {
  cfg <- cs_config(toy_config())
  cfg$labels <- list(sample = "airway sample", samples = "airway samples")
  p <- suppressWarnings(cs_run(cfg, out_dir = tempfile("cslab"), verify = FALSE, permutations = 99))
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  units <- unique(unlist(lapply(fj[grepl("[|]steps[|]", vapply(fj, `[[`, "", "id"))], `[[`, "unit")))
  expect_equal(units, "% of airway sample reads")
})

test_that("the verification bundle is self-describing and finding ids are unique", {
  out <- tempfile("csbundle")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  ids <- vapply(fj, `[[`, "", "id")
  expect_false(anyDuplicated(ids) > 0)
  smp <- utils::read.delim(file.path(p$out_dir, "standard", "samples.tsv"))
  expect_true("dna_conc" %in% names(smp))
  pj <- jsonlite::read_json(file.path(p$out_dir, "standard", "params.json"))
  expect_true(all(c("top_n", "enrichment_fold", "fold_change", "seed") %in% names(pj)))
  expect_equal(pj$decontam$short_A_R1$method, "combined")
  expect_true(all(c("method", "threshold", "levels", "libraries") %in% names(pj$decontam$short_A_R1)))
  expect_length(pj$groups, 4)
  expect_true(is.list(pj$groups))
  expect_true(all(vapply(fj, function(x) is.null(x$verified), TRUE)))
  raw <- paste(readLines(file.path(p$out_dir, "findings.json")), collapse = "")
  expect_match(raw, "\"verified\": null")
})

test_that("each stage stops plainly when the stage it needs has not run", {
  p <- cs_read(fx_config(list(list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp"))))
  expect_error(cs_decontam(p), "cs_decontam needs cs_filter first", fixed = TRUE)
  expect_error(cs_summary(p), "cs_summary needs cs_filter first", fixed = TRUE)
  expect_error(cs_robust(p), "cs_robust needs cs_summary first", fixed = TRUE)
  expect_error(cs_confound(p), "cs_confound needs cs_summary first", fixed = TRUE)
  expect_error(cs_confound(toy_project("summary")), "cs_confound needs cs_robust first", fixed = TRUE)
})

test_that("cs_decontam stops with the cs_summary message when a classification has no analysis libraries", {
  p <- toy_project("filter")
  p$filtered$short_A_R1$analysis_libs <- character(0)
  expect_error(cs_decontam(p), "classification 'short_A_R1' has no analysis libraries in any configured group")
  expect_error(cs_summary(p), "classification 'short_A_R1' has no analysis libraries in any configured group")
})
