test_that("planted truth (c): the one-patient Haemophilus signal is patient-clustered", {
  pp <- toy_project("confound")$confound$per_patient
  h <- pp[pp$type == "subset" & pp$genus == "Haemophilus" & pp$classification == "short_A_R1", ]
  expect_false(h$holds_per_patient)
  expect_true(h$patient_clustered)
  expect_equal(h$top_patient, "P01")
})

test_that("planted truth (d): the B4 Escherichia signal is batch-concentrated, not patient-clustered", {
  pp <- toy_project("confound")$confound$per_patient
  e <- pp[pp$type == "subset" & pp$genus == "Escherichia" & pp$classification == "short_A_R1", ]
  expect_true(e$batch_concentrated)
  expect_equal(e$top_batch, "B4")
  expect_false(e$patient_clustered)
})

test_that("variance explained and the site gradient are reported", {
  cf <- toy_project("confound")$confound
  v <- cf$variance[cf$variance$classification == "short_A_R1", ]
  expect_true(all(c("group", "batch", "patient", "sex", "smoking") %in% v$variable))
  expect_true(all(v$r2 >= 0 & v$r2 <= 1))
  expect_true(all(c("proximal_mean", "distal_mean", "p") %in% names(cf$site)))
})

test_that("site arms only include libraries with a known site", {
  p <- toy_project("robust")
  prox <- unlist(p$config$site$proximal)
  hi <- p$summary[[1]]$libs[p$summary[[1]]$grp %in% "High"]
  hi_prox <- hi[p$samples$site[match(hi, p$samples$sample_code)] %in% prox]
  p$samples$site[p$samples$sample_code %in% head(hi_prox, 2)] <- NA
  cf <- cs_confound(p, permutations = 9)$confound
  id <- names(p$summary)[1]
  r <- cf$site[cf$site$classification == id & cf$site$group == "High", ]
  smi <- p$summary[[id]]
  known <- sum(!is.na(p$samples$site[match(smi$libs[smi$grp %in% "High"], p$samples$sample_code)]))
  expect_equal(r$proximal_n + r$distal_n, known)
})

test_that("top patient share is computed over libraries with a known patient", {
  p <- toy_project("robust")
  id <- "short_A_R1"; smi <- p$summary[[id]]
  hi <- smi$libs[smi$grp %in% "High"]
  others <- setdiff(hi[p$samples$patient[match(hi, p$samples$sample_code)] != "P01"], NA)
  p$samples$patient[p$samples$sample_code %in% head(others, ceiling(length(others) / 2))] <- NA
  pp <- cs_confound(p, permutations = 9)$confound$per_patient
  h <- pp[pp$type == "subset" & pp$genus == "Haemophilus" & pp$classification == id, ]
  expect_equal(h$top_patient, "P01")
  expect_equal(h$top_patient_share, 1)
})

test_that("a variable with one library per level does not abort the variance screen", {
  p <- toy_project("robust")
  p$samples$libid <- p$samples$sample_code
  p$config$variables <- c(unlist(p$config$variables), "libid")
  expect_no_warning(res <- cs_confound(p, permutations = 9))
  cf <- res$confound
  expect_true(any(grepl("libid", cf$notes)) || "libid" %in% cf$variance$variable)
})
