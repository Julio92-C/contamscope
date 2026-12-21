test_that("cs_summary gives groups, top genera, core, beneath, intersections and resampling", {
  p <- toy_project("summary")
  sm <- p$summary$short_A_R1
  expect_equal(sm$groups$group, c("Normal", "Low", "High", "Cancer"))
  expect_true(all(sm$groups$libraries > 0))
  expect_equal(sum(sm$groups$libraries), length(sm$libs))
  expect_true("Staphylococcus" %in% sm$core$genus)
  expect_equal(sm$core$genus[1], sm$core$genus[which.max(sm$core$score)])
  expect_equal(max(sm$top$rank), p$config$top_n)
  expect_true(all(sm$beneath$rank > p$config$top_n))
  expect_equal(sum(sm$intersections$genera), nrow(sm$rel))
  expect_true(all(sm$resampling$lo <= sm$resampling$hi))
  # the resampling unit is the patient, so it draws at the smallest group's patient count, and every
  # group gets an interval - drawing the smallest one without replacement would return it whole
  expect_equal(unique(sm$resampling$unit), "patient")
  expect_equal(unique(sm$resampling$n), min(sm$groups$patients))
  expect_true(all(sm$resampling$lo < sm$resampling$hi))
  bg <- sm$by_group
  # P01 gave 8 of High's 24 libraries and is the only patient carrying Haemophilus over the load cut.
  # Counted by library that is a third of the group; counted by patient it is one person of 17.
  expect_equal(bg$high_load_share[bg$group == "High" & bg$genus == "Haemophilus"], 1 / 17)
  hi <- sm$libs[sm$grp == "High"]
  expect_equal(mean(sm$rel["Haemophilus", hi] > p$config$high_load), 8 / 24)
  expect_true(all(abs(tapply(bg$mean_rel, bg$group, sum) - 1) < 1e-9))
  # a group mean is a mean over patients: recomputed by hand from P01's own mean and the singletons
  pat <- p$samples$patient[match(hi, p$samples$sample_code)]
  expect_equal(bg$mean_rel[bg$group == "High" & bg$genus == "Haemophilus"],
               mean(tapply(sm$rel["Haemophilus", hi], pat, mean)))
  expect_setequal(sm$comparisons$set, c("Progressive", "Regressive", "Normal (Progressive patients)", "Normal (Regressive patients)"))
})

.drop_cancer <- function(p, id = "short_A_R1") {
  s <- p$samples
  cancer_libs <- s$sample_code[as.character(s$group) == "Cancer"]
  p$filtered[[id]]$analysis_libs <- setdiff(p$filtered[[id]]$analysis_libs, cancer_libs)
  p
}

test_that("cs_summary handles an empty group and an empty core without error or warning", {
  p <- .drop_cancer(toy_project("filter"))
  expect_no_warning(p2 <- cs_summary(p))
  sm <- p2$summary$short_A_R1
  expect_equal(nrow(sm$core), 0)
  expect_true(all(c("classification", "genus", "mean_rel", "prevalence", "score") %in% names(sm$core)))
  expect_equal(sm$groups$libraries[sm$groups$group == "Cancer"], 0)
  expect_true(all(is.finite(sm$resampling$n)))
})

test_that("cs_summary stops clearly when no group has libraries", {
  p <- toy_project("filter")
  p$filtered$short_A_R1$analysis_libs <- character(0)
  expect_error(cs_summary(p), "short_A_R1")
})

test_that("genera absent from a group are never sample-enriched", {
  bm <- toy_project("summary")$summary$short_A_R1$beneath
  expect_true(any(bm$mean_rel == 0))
  expect_false(any(bm$sample_enriched[bm$mean_rel == 0]))
})

test_that("cs_summary copes with a classification without controls", {
  p <- toy_project("filter")
  p$filtered$short_A_R1$controls <- character(0)
  expect_no_error(p2 <- cs_summary(p))
  expect_false(anyNA(p2$summary$short_A_R1$beneath$control_mean))
  expect_true(all(p2$summary$short_A_R1$beneath$control_mean == 0))
})
