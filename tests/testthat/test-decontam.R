test_that("cs_decontam reports thresholds, scores and sample/control classes", {
  p <- toy_project("decontam")
  d <- p$decontam
  expect_setequal(unique(d$thresholds$method), c("prevalence", "combined"))
  expect_equal(nrow(d$thresholds), 8 * 2 * 3)
  sc <- d$scores[d$scores$classification == "short_A_R1", ]
  expect_lt(sc$p_combined[sc$taxon == "Ralstonia"], 0.1)              # (a)
  expect_gte(sc$p_combined[sc$taxon == "Acinetobacter"], 0.1)         # (b)
  expect_gt(sc$rho_dna_conc_raw[sc$taxon == "Acinetobacter"], 0)
  cl <- d$classes[d$classes$classification == "short_A_R1", ]
  expect_equal(cl$class[cl$genus == "Acinetobacter"], "control-dominant")
  expect_equal(cl$class[cl$genus == "Haemophilus"], "sample-enriched")
  expect_true(all(cl$class %in% c("sample-enriched", "shared", "control-dominant")))
})

test_that("the threshold table scores exactly what the filter scored (toy, combined at 0.1)", {
  p <- toy_project("decontam")
  th <- p$decontam$thresholds
  for (id in names(p$filtered)) {
    fo <- p$filtered[[id]]
    k <- th$classification == id & th$method == fo$method & th$threshold == 0.1 & th$level == "genus"
    expect_equal(sum(k), 1, info = id)
    expect_equal(th$flagged[k], length(fo$removed), info = id)
  }
})

test_that("the threshold table follows the filter's read minimum, removed genera, libraries and levels", {
  amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
  p <- cs_read(fx_config(list(amp), list(filter = list(min_reads_taxon = 35, min_lib_reads = 10,
       remove_genera = list("Streptococcus"),
       decontam = list(method = "prevalence", threshold = 0.5, levels = list("genus"), libraries = "all")))))
  p <- cs_decontam(cs_filter(p))
  fo <- p$filtered$amp
  th <- p$decontam$thresholds
  expect_equal(unique(th$level), "genus")
  expect_equal(fo$decontam_input$libs, colnames(p$tables$amp$counts))
  expect_equal(unique(th$method), "prevalence")
  gen_removed <- intersect(fo$removed, fo$flags$taxon[fo$flags$level == "genus"])
  expect_equal(th$flagged[th$method == "prevalence" & th$threshold == 0.5 & th$level == "genus"], length(gen_removed))
  sc <- p$decontam$scores
  expect_false("Streptococcus" %in% sc$taxon)
  expect_true(all(c("taxon", "level") %in% names(sc)))
  expect_equal(sort(sc$taxon[sc$level == "genus"]), sort(fo$flags$taxon[fo$flags$level == "genus"]))
})
