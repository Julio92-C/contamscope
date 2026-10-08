test_that("cs_decontam reports thresholds, scores and tissue/control classes", {
  p <- toy_project("decontam")
  d <- p$decontam
  expect_setequal(unique(d$thresholds$method), c("prevalence", "combined"))
  expect_equal(nrow(d$thresholds), 8 * 2 * 3)
  sc <- d$scores[d$scores$classification == "short_A_R1", ]
  expect_lt(sc$p_combined[sc$genus == "Ralstonia"], 0.1)              # (a)
  expect_gte(sc$p_combined[sc$genus == "Acinetobacter"], 0.1)         # (b)
  expect_gt(sc$rho_dna_conc_raw[sc$genus == "Acinetobacter"], 0)
  cl <- d$classes[d$classes$classification == "short_A_R1", ]
  expect_equal(cl$class[cl$genus == "Acinetobacter"], "control-dominant")
  expect_equal(cl$class[cl$genus == "Haemophilus"], "tissue-enriched")
  expect_true(all(cl$class %in% c("tissue-enriched", "shared", "control-dominant")))
})
