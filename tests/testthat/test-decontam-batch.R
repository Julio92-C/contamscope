# decontam estimated within each processing batch (filter$decontam$batch: true)

batch_toy <- function(batch = TRUE, combine = "minimum", unit = "library") {
  cfg <- cs_config(toy_config())
  cfg$filter$decontam$batch <- batch
  cfg$filter$decontam$batch_combine <- combine
  cfg$filter$decontam$unit <- unit
  cfg
}

test_that("the batch settings are validated", {
  cfg <- cs_config(toy_config())
  expect_false(.decontam_cfg(cfg, "short_A_R1")$batch)
  expect_equal(.decontam_cfg(cfg, "short_A_R1")$batch_combine, "minimum")
  cfg$filter$decontam$batch <- "yes"
  expect_error(.decontam_cfg(cfg, "short_A_R1"), "batch for short_A_R1 must be true or false")
  cfg$filter$decontam$batch <- TRUE
  cfg$filter$decontam$batch_combine <- "mean"
  expect_error(.decontam_cfg(cfg, "short_A_R1"), "batch_combine 'mean'")
})

test_that("cs_decontam_flags passes the batches to decontam (prevalence and frequency)", {
  set.seed(3)
  n <- 24; neg <- rep(c(TRUE, FALSE, FALSE, FALSE), 6); bat <- rep(c("B1", "B2"), each = 12)
  conc <- ifelse(neg, NA, runif(n, 1, 20))
  mat <- matrix(rpois(6 * n, 20), nrow = 6, dimnames = list(paste0("t", 1:6), paste0("L", 1:n)))
  mat["t1", neg] <- 200; mat["t2", !neg] <- round(500 / conc[!neg])
  for (cmb in c("minimum", "product", "fisher")) {
    fl <- cs_decontam_flags(mat, neg, conc, "combined", 0.1, batch = bat, batch_combine = cmb)
    ref_prev <- decontam::isContaminant(t(mat), neg = neg, method = "prevalence", batch = bat, batch.combine = cmb)$p
    use <- !neg
    ref_freq <- decontam::isContaminant(t(mat[, use]), conc = conc[use], method = "frequency",
                                        batch = bat[use], batch.combine = cmb)$p
    expect_equal(fl$p_prevalence, ref_prev, info = cmb)
    expect_equal(fl$p_frequency, ref_freq, info = cmb)
  }
  # without batches the scores are unchanged from before
  fl0 <- cs_decontam_flags(mat, neg, conc, "combined", 0.1)
  expect_equal(fl0$p_prevalence, decontam::isContaminant(t(mat), neg = neg, method = "prevalence")$p)
})

test_that("a batch without controls adds no prevalence evidence; its frequency test still runs", {
  set.seed(4)
  n <- 20; bat <- rep(c("B1", "B2"), each = 10); neg <- c(rep(c(TRUE, FALSE), 5), rep(FALSE, 10))
  conc <- ifelse(neg, NA, runif(n, 1, 20))
  mat <- matrix(rpois(4 * n, 30), nrow = 4, dimnames = list(paste0("t", 1:4), paste0("L", 1:n)))
  fl <- cs_decontam_flags(mat, neg, conc, "combined", 0.1, batch = bat)
  only_b1 <- bat == "B1"
  expect_equal(fl$p_prevalence,
               decontam::isContaminant(t(mat[, only_b1]), neg = neg[only_b1], method = "prevalence")$p)
  expect_false(anyNA(fl$p_frequency))
})

test_that("a batch with fewer than two libraries stops with a clear message", {
  mat <- matrix(5, nrow = 3, ncol = 6, dimnames = list(paste0("t", 1:3), paste0("L", 1:6)))
  neg <- c(TRUE, FALSE, FALSE, TRUE, FALSE, FALSE)
  expect_error(cs_decontam_flags(mat, neg, NULL, "prevalence", 0.1, batch = c("B1", "B1", "B1", "B2", "B2", "B3")),
               "batch B3 has 1 library")
  expect_error(cs_decontam_flags(mat, neg, NULL, "prevalence", 0.1, batch = c("B1", "B1", NA, "B2", "B2", "B2")),
               "no batch")
})

test_that("the per-patient prevalence collapses patients within each batch", {
  mat <- matrix(c(10, 0, 10, 0, 10, 10, 0, 10), nrow = 1, dimnames = list("t1", paste0("L", 1:8)))
  cp <- .collapse_patients(mat, patient = c("P1", "P1", "P1", "P2", NA, NA, "P3", "P3"),
                           is_control = c(FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, FALSE),
                           batch = c("B1", "B1", "B2", "B2", "B1", "B2", "B2", "B2"))
  # P1 gave libraries in two batches, so it stays two columns; P3 is one
  expect_equal(sum(grepl("P1", colnames(cp$mat))), 2)
  expect_equal(sum(grepl("P3", colnames(cp$mat))), 1)
  expect_equal(length(cp$batch), ncol(cp$mat))
  expect_equal(unname(cp$batch[cp$is_control]), c("B1", "B2"))
})

test_that("a toy run with batch: true removes what its flags say, and records the settings", {
  p <- cs_decontam(cs_filter(suppressWarnings(cs_check(cs_read(batch_toy(TRUE, "fisher"))))))
  q <- toy_project("decontam")
  for (id in names(p$filtered)) {
    fo <- p$filtered[[id]]
    expect_equal(fo$decontam_input$batch_combine, "fisher", info = id)
    expect_equal(length(fo$decontam_input$batch), length(fo$decontam_input$libs), info = id)
    fl <- fo$flags
    expect_equal(sort(fo$removed), sort(as.character(fl$taxon[!is.na(fl$p) & fl$p < 0.1])), info = id)
  }
  # the within-batch scores are not the pooled ones
  expect_false(isTRUE(all.equal(p$filtered$short_A_R1$flags$p_prevalence, q$filtered$short_A_R1$flags$p_prevalence)))
  f <- cs_findings(cs_confound(cs_robust(cs_summary(p)), permutations = 9))
  ids <- vapply(f, `[[`, "", "id")
  expect_true("config|decontam|short_A_R1|batch" %in% ids)
  expect_equal(f[[match("config|decontam|short_A_R1|batch_combine", ids)]]$value, "fisher")
})

test_that("cs_check stops when batch is on but the sample sheet has no batch column", {
  cfg <- batch_toy(TRUE)
  p <- cs_read(cfg)
  p$samples$batch <- NA
  expect_error(cs_check(p), "batch: true needs a batch column")
})

test_that("cs_check warns about batches without negative controls", {
  p <- cs_read(batch_toy(TRUE))
  ctl <- p$samples$is_control & p$samples$batch %in% "B4"
  p$samples$batch[ctl] <- "B3"
  w <- testthat::capture_warnings(cs_check(p))
  expect_true(any(grepl("short_A_R1: batch B4 has no negative control", w)))
})
