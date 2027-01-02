# A negative control without reads (#17): it counts in the control prevalence, not in the control mean shares
amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
run_amp <- function(edit = identity) {
  p <- edit(cs_read(fx_config(list(amp), list(top_n = 1))))
  suppressWarnings(cs_summary(cs_decontam(cs_filter(cs_check(p)))))
}
empty_c2 <- function(p) { p$tables$amp$counts[, "C2"] <- 0; p }
drop_c2 <- function(p) { p$tables$amp <- cs_cols(p$tables$amp, setdiff(colnames(p$tables$amp$counts), "C2")); p }

test_that("control mean shares leave out a control without reads", {
  e <- run_amp(empty_c2); d <- run_amp(drop_c2)
  # C1 alone has 5 Streptococcus and 40 Acinetobacter reads with a genus
  cl <- e$decontam$classes
  expect_equal(cl$control_mean_pct[cl$genus == "Streptococcus"], 100 * 5 / 45)
  expect_equal(cl, d$decontam$classes)
  expect_equal(e$summary$amp$beneath, d$summary$amp$beneath)
  expect_equal(e$filtered$amp$controls, c("C1", "C2"))      # still one of the controls
})

test_that("figure 03 counts the empty control in prevalence and not in the mean share", {
  val <- function(p, set, measure) {
    x <- .spec_03()$data(p, "amp")
    x$value[x$genus == "Acinetobacter" & x$set == set & x$measure == measure]
  }
  e <- run_amp(empty_c2); d <- run_amp(drop_c2)
  expect_equal(val(e, "control", "prevalence"), 50)
  expect_equal(val(d, "control", "prevalence"), 100)
  expect_equal(val(e, "control", "share"), val(d, "control", "share"))
  expect_gt(val(e, "control", "share"), 0)
})

test_that("cs_check names the controls without genus reads, once per classification", {
  p <- empty_c2(cs_read(fx_config(list(amp))))
  w <- capture_warnings(q <- cs_check(p))
  hit <- grep("without reads assigned to a genus", w, value = TRUE)
  expect_length(hit, 1)
  expect_match(hit, "amp: 1 of 2 negative controls .*C2.*prevalence.*mean share")
  expect_true(hit %in% q$notes)                             # and so in run_log.txt
  expect_false(any(grepl("without reads assigned", capture_warnings(cs_check(cs_read(fx_config(list(amp))))))))
})

test_that("with every control empty the control means are zero, not NaN", {
  m <- rbind(GenusA = c(C1 = 0, C2 = 0), GenusB = c(0, 0))
  expect_equal(.control_mean(m), c(GenusA = 0, GenusB = 0))
  m <- cbind(C1 = c(GenusA = 40, GenusB = 60), C2 = c(20, 80), C3 = c(0, 0))
  expect_equal(.control_mean(m), c(GenusA = 0.3, GenusB = 0.7))      # the example of #17
})
