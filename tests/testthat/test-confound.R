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
