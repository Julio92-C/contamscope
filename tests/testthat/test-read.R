amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
wf <- list(id = "wf", platform = "P2", adapter = "wf16s", path = "wf/abundance_table_species.tsv")

test_that("cs_read builds a project, standardises the sheet and aligns libraries", {
  p <- cs_read(fx_config(list(amp, wf)))
  expect_s3_class(p, "cs_project")
  expect_equal(names(p$tables), c("amp", "wf"))
  expect_equal(levels(p$samples$group), c("N", "T"))
  expect_equal(p$samples$is_control, c(FALSE, FALSE, FALSE, FALSE, TRUE, TRUE))
  expect_equal(p$samples$dna_conc[1], 10)
  expect_equal(colnames(p$tables$wf$counts), c("S1", "S2", "S3", "C1"))
  expect_equal(cs_meta(p$tables$wf, "platform"), "P2")
  expect_true(any(grepl("absent", p$notes)))
})

test_that("a missing output is listed as pending", {
  p <- cs_read(fx_config(list(amp, list(id = "gone", platform = "P1", adapter = "wf16s", path = "nothing.tsv"))))
  expect_equal(p$pending, "gone")
})

test_that("cs_read stops on unknown adapters and unmatched libraries", {
  expect_error(cs_read(fx_config(list(list(id = "x", platform = "P", adapter = "nope", path = "amp")))), "unknown adapter")
  expect_error(cs_read(fx_config(list(amp), list(columns = list(sample_code = "bt")))), "duplicated sample codes")
  sheet2 <- file.path(fx_dir(), "samples_other.tsv")
  writeLines(c("code\tgrp\tctrl", "X1\tN\tFALSE", "X2\tT\tFALSE", "XC\t\tTRUE"), sheet2)
  expect_error(cs_read(fx_config(list(amp), list(sample_sheet = "samples_other.tsv",
    columns = list(patient = NULL, batch = NULL, dna_conc = NULL)))), "matches the sample sheet")
})

test_that("cs_check passes a good project and warns about missing optional columns", {
  p <- cs_read(fx_config(list(amp)))
  expect_no_error(cs_check(p))
  p2 <- cs_read(fx_config(list(amp), list(columns = list(dna_conc = NULL))))
  p2$samples$dna_conc <- NA_real_
  expect_warning(cs_check(p2), "dna_conc")
})

test_that("cs_check stops on missing controls, empty taxonomy and precomputed decontam without a table", {
  p <- cs_read(fx_config(list(amp)))
  p$samples$is_control <- FALSE
  expect_error(cs_check(p), "no negative controls")
  p <- cs_read(fx_config(list(amp)))
  p$tables$amp$lineage$genus <- NA
  expect_error(cs_check(p), "genus")
  p <- cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "precomputed")))))
  expect_error(cs_check(p), "precomputed")
})

test_that("cs_check stops on a comparison column, subset group, variable or site column that does not exist", {
  cmp <- function(...) list(comparisons = list(c(list(id = "cmp", levels = list("x")), list(...))))
  expect_error(cs_check(cs_read(fx_config(list(amp), cmp(column = "nope")))), "column 'nope'.*samples.tsv")
  expect_error(cs_check(cs_read(fx_config(list(amp), cmp(column = "patient", subset_group = "Q")))),
               "subset_group 'Q'.*groups")
  expect_error(cs_check(cs_read(fx_config(list(amp), list(variables = list("smoking"))))), "variable 'smoking'.*samples.tsv")
  expect_error(cs_check(cs_read(fx_config(list(amp), list(site = list(proximal = list("Trachea")))))), "site.*samples.tsv")
})

test_that("group values that are neither groups nor controls are noted", {
  sheet <- file.path(fx_dir(), "samples_extra.tsv")
  writeLines(c("code\tgrp\tctrl", "S1\tN\tFALSE", "S2\tR\tFALSE", "S3\tT\tFALSE", "S4\tQ\tFALSE",
               "C1\t\tTRUE", "C2\tBlank\tTRUE"), sheet)
  p <- cs_read(fx_config(list(amp), list(sample_sheet = "samples_extra.tsv",
    columns = list(patient = NULL, batch = NULL, dna_conc = NULL))))
  expect_true(any(grepl("2 sample-sheet libraries have a group not listed under groups: Q, R", p$notes, fixed = TRUE)))
})
