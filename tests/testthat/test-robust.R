test_that(".verdict names robust, platform-only and classification-dependent findings", {
  pl <- c("P1", "P1", "P2", "P2")
  expect_equal(.verdict(c(TRUE, TRUE, TRUE, TRUE), pl), "robust")
  expect_equal(.verdict(c(TRUE, TRUE, FALSE, FALSE), pl), "P1 only")
  expect_equal(.verdict(c(TRUE, FALSE, TRUE, FALSE), pl), "classification-dependent")
  expect_equal(.verdict(c(FALSE, FALSE, FALSE, FALSE), pl), "not reproduced")
})

test_that("cs_robust finds the planted subset signals and checks them in all classifications", {
  p <- toy_project("robust")
  gr <- p$robust$grid
  # Planted truth (c), the Haemophilus signal, lives entirely in P01's 8 libraries. Counted by
  # library it clears the one-in-ten floor (8 of 24); counted by patient it is 1 of 17 and never
  # becomes a statement at all - the grid now refuses it instead of the per-patient check catching it
  # afterwards. Planted truth (d), the B4 Escherichia signal, is spread over several patients in that
  # batch, so it survives patient averaging and is still there to be caught as batch-concentrated.
  h <- gr[gr$type == "subset" & gr$genus == "Haemophilus" & gr$group == "High", ]
  expect_equal(nrow(h), 0)
  e <- gr[gr$type == "subset" & gr$genus == "Escherichia" & gr$group == "High", ]
  expect_equal(nrow(e), 1)
  expect_true(all(grepl("patients average", gr$statement[gr$type == "subset"])))
  expect_true(all(c("short_A_R1", "long_B_R2") %in% names(gr)))
  ag <- p$robust$agreement
  expect_equal(nrow(ag), 8)
  expect_true(all(ag$median_bray_curtis >= 0 & ag$median_bray_curtis <= 1))
  cr <- p$robust$cross
  expect_equal(nrow(cr), 4)
  expect_true(all(cr$paired_libraries > 0))
  expect_true(all(cr$bray_curtis_paired <= cr$bray_curtis_unpaired))
})
