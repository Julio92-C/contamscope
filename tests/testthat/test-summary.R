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
  bg <- sm$by_group
  expect_equal(bg$high_load_share[bg$group == "High" & bg$genus == "Haemophilus"], 8 / 24)
  expect_true(all(abs(tapply(bg$mean_rel, bg$group, sum) - 1) < 1e-9))
  expect_setequal(sm$comparisons$set, c("Progressive", "Regressive", "Normal (Progressive patients)", "Normal (Regressive patients)"))
})
