test_that("cs_decontam reports thresholds, scores and sample/control classes", {
  p <- toy_project("decontam")
  d <- p$decontam
  expect_setequal(unique(d$thresholds$method), c("prevalence", "combined"))
  expect_setequal(unique(d$thresholds$unit), c("library", "patient"))
  expect_equal(nrow(d$thresholds), 8 * 2 * 2 * 3)   # classifications x methods x units x thresholds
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
    k <- th$classification == id & th$method == fo$method & th$threshold == 0.1 & th$level == "genus" &
         th$unit == fo$decontam_input$unit
    expect_equal(sum(k), 1, info = id)
    expect_equal(th$flagged[k], length(fo$removed), info = id)
  }
})

test_that("the prevalence test is reported per library and per patient, and the unit decides removal", {
  p <- toy_project("decontam")
  fl <- p$filtered$short_A_R1$flags
  expect_true(all(c("p_prevalence", "p_prevalence_patient", "p", "p_patient", "unit",
                    "prev_control_patients", "prev_sample_patients") %in% names(fl)))
  # the toy's default unit is the library, so that is what the removal followed
  expect_equal(unique(fl$unit), "library")
  expect_equal(sort(p$filtered$short_A_R1$removed),
               sort(fl$taxon[!is.na(fl$p) & fl$p < 0.1]))
  # collapsing cannot raise a count: a patient's libraries become one column
  ok <- !is.na(fl$prev_sample_patients)
  expect_true(all(fl$prev_sample_patients[ok] <= fl$prev_sample[ok]))
  expect_true(all(fl$prev_sample_patients[ok] >= 1 | fl$prev_sample[ok] == 0))
  # P01 gave 8 of the libraries, so for at least one taxon the two counts must differ
  expect_true(any(fl$prev_sample_patients[ok] < fl$prev_sample[ok]))

  # switching the unit changes which taxa are removed, and nothing else about the run
  cfg <- cs_config(toy_config())
  cfg$filter$decontam$unit <- "patient"
  q <- cs_decontam(cs_filter(suppressWarnings(cs_check(cs_read(cfg)))))
  fq <- q$filtered$short_A_R1$flags
  expect_equal(unique(fq$unit), "patient")
  expect_equal(sort(q$filtered$short_A_R1$removed), sort(fq$taxon[!is.na(fq$p_patient) & fq$p_patient < 0.1]))
  # the library-unit p-values are still computed and reported under either setting
  expect_equal(fq$p_prevalence, fl$p_prevalence)
  th <- q$decontam$thresholds
  expect_setequal(unique(th$unit), c("library", "patient"))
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
  expect_equal(th$flagged[th$method == "prevalence" & th$threshold == 0.5 & th$level == "genus" &
                          th$unit == "library"], length(gen_removed))
  sc <- p$decontam$scores
  expect_false("Streptococcus" %in% sc$taxon)
  expect_true(all(c("taxon", "level") %in% names(sc)))
  expect_equal(sort(sc$taxon[sc$level == "genus"]), sort(fo$flags$taxon[fo$flags$level == "genus"]))
})
