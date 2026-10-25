synthetic <- function() {
  set.seed(3)
  conc <- c(seq(2, 40, length.out = 20), rep(NA, 6))
  ctrl <- c(rep(FALSE, 20), rep(TRUE, 6))
  real <- c(round(100 * conc[1:20] * runif(20, 0.9, 1.1)), c(0, 0, 3, 0, 0, 0))
  contam <- c(round(400 * runif(20, 0.9, 1.1)), round(runif(6, 300, 500)))
  ctrl_only <- c(c(rep(0, 17), 5, 6, 4), round(runif(6, 50, 80)))
  m <- rbind(Real = real, Contam = contam, CtrlOnly = ctrl_only)
  colnames(m) <- c(sprintf("T%02d", 1:20), sprintf("C%d", 1:6))
  list(m = m, ctrl = ctrl, conc = conc)
}

test_that("prevalence flags a control-dominated genus, combined also flags a reagent signal", {
  x <- synthetic()
  prev <- cs_decontam_flags(x$m, x$ctrl, method = "prevalence", threshold = 0.5)
  expect_true(prev$contaminant[prev$taxon == "CtrlOnly"])
  expect_false(prev$contaminant[prev$taxon == "Real"])
  comb <- cs_decontam_flags(x$m, x$ctrl, x$conc, method = "combined", threshold = 0.1)
  expect_true(comb$contaminant[comb$taxon == "Contam"])
  expect_false(comb$contaminant[comb$taxon == "Real"])
  expect_true(all(is.na(prev$p_frequency)))
})

test_that("combined needs DNA concentration", {
  x <- synthetic()
  expect_error(cs_decontam_flags(x$m, x$ctrl, rep(NA, 26), method = "combined"), "DNA concentration")
})

amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp", decontaminated = TRUE)

test_that("cs_filter applies the steps in order and the read accounting adds up", {
  p <- cs_filter(cs_read(fx_config(list(amp), list(filter = list(min_reads_taxon = 35, min_lib_reads = 10,
       remove_genera = list("Streptococcus"), decontam = list(method = "prevalence", threshold = 0.5))))))
  f <- p$filtered$amp
  expect_equal(sum(f$steps$pct), 100)
  expect_equal(f$steps$step, c("non-bacterial / unassigned", "taxon below read minimum", "removed genera", "decontam", "libraries below depth", "retained"))
  expect_false("Streptococcus" %in% f$filt$lineage$genus)
  expect_equal(f$sample_libs, c("S1", "S2", "S3", "S4"))
  expect_equal(f$controls, c("C1", "C2"))
  expect_true(all(f$analysis_libs %in% f$sample_libs))
})

test_that("precomputed decontam uses the pipeline's decontaminated table first", {
  p <- cs_filter(cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "precomputed"))))))
  f <- p$filtered$amp
  expect_equal(f$steps$step[1], "decontam (precomputed)")
  expect_false("Acinetobacter" %in% f$filt$lineage$genus)
  expect_equal(sum(f$steps$pct), 100)
})

test_that("auto chooses combined when DNA concentration is available", {
  p <- cs_filter(cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "auto"))))))
  expect_equal(p$filtered$amp$method, "combined")
})

test_that("precomputed method without a decontaminated table stops with a clear message", {
  p <- cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "precomputed")))))
  attr(p$tables$amp, "decontaminated") <- NULL
  expect_error(cs_filter(p), "decontaminated table")
})

test_that("auto ignores zero DNA concentrations when choosing the method", {
  p <- cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "auto")))))
  p$samples$dna_conc[!is.na(p$samples$group)] <- 0
  expect_equal(cs_filter(p)$filtered$amp$method, "prevalence")
})

test_that("prevalence decontam without negative control libraries stops", {
  p <- cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "prevalence")))))
  p$samples$is_control <- FALSE
  expect_error(cs_filter(p), "no negative control")
})

test_that("precomputed path tolerates a decontaminated table missing a sample library", {
  amp_dec <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp", decontaminated = TRUE)
  p <- cs_read(fx_config(list(amp_dec), list(filter = list(decontam = list(method = "precomputed")))))
  attr(p$tables$amp, "decontaminated") <- cs_cols(attr(p$tables$amp, "decontaminated"),
                                                  setdiff(colnames(attr(p$tables$amp, "decontaminated")$counts), "S4"))
  f <- cs_filter(p)$filtered$amp
  expect_false("S4" %in% f$analysis_libs)
  expect_equal(sum(f$steps$pct), 100)
})

test_that("a decontam level with no taxa is skipped", {
  p <- cs_read(fx_config(list(amp), list(filter = list(remove_genera = list("Staphylococcus"),
       decontam = list(method = "prevalence", levels = list("genus", "species"))))))
  f <- cs_filter(p)$filtered$amp
  expect_equal(unique(f$flags$level), "genus")
})

test_that("auto and cs_decontam agree that two positive DNA concentrations are too few for combined", {
  p <- cs_read(fx_config(list(amp), list(filter = list(decontam = list(method = "auto")))))
  p$samples$dna_conc[match(c("S1", "S2", "S3", "S4"), p$samples$sample_code)] <- c(0, 0, 5, 6)
  p <- cs_filter(p)
  expect_equal(p$filtered$amp$method, "prevalence")
  expect_no_error(d <- cs_decontam(p))
  expect_equal(unique(d$decontam$thresholds$method), "prevalence")
  expect_false(.can_combine(c(0, 0, 5, 6, NA), c(FALSE, FALSE, FALSE, FALSE, TRUE)))
  expect_true(.can_combine(c(1, 0, 5, 6, 9), c(FALSE, FALSE, FALSE, FALSE, TRUE)))
})

test_that("reads of libraries below depth are their own step and retained counts only analysis libraries", {
  for (m in c("prevalence", "precomputed")) {
    p <- cs_filter(cs_read(fx_config(list(amp), list(filter = list(min_reads_taxon = 1, min_lib_reads = 105,
         decontam = list(method = m, threshold = 0.5))))))
    f <- p$filtered$amp
    st <- stats::setNames(f$steps$reads, f$steps$step)
    below <- setdiff(f$sample_libs, f$analysis_libs)
    expect_true(length(below) > 0 && length(f$analysis_libs) > 0, info = m)
    expect_equal(names(st)[length(st) - 1:0], c("libraries below depth", "retained"), info = m)
    expect_equal(st[["libraries below depth"]], sum(f$filt$counts[, below]), info = m)
    expect_equal(st[["retained"]], sum(f$filt$counts[, f$analysis_libs]), info = m)
    expect_equal(sum(f$steps$pct), 100, info = m)
  }
})

test_that("a level with a single taxon is scored without error", {
  x <- synthetic()
  one <- x$m["Contam", , drop = FALSE]
  prev <- cs_decontam_flags(one, x$ctrl, method = "prevalence", threshold = 0.5)
  expect_equal(nrow(prev), 1)
  expect_equal(prev$taxon, "Contam")
  expect_true(all(c("p_prevalence", "p_frequency", "p", "contaminant", "prev_control", "prev_sample") %in% names(prev)))
  expect_false(is.na(prev$p_prevalence))
  comb <- cs_decontam_flags(one, x$ctrl, x$conc, method = "combined", threshold = 0.1)
  expect_equal(nrow(comb), 1)
  expect_false(is.na(comb$p_frequency))
  expect_false(is.na(comb$p))
  expect_type(comb$contaminant, "logical")
  none <- cs_decontam_flags(x$m[0, , drop = FALSE], x$ctrl, method = "prevalence")
  expect_equal(nrow(none), 0)
})
