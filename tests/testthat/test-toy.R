test_that("the toy project reads, validates and filters in all eight classifications", {
  p <- toy_project("filter")
  expect_equal(length(p$tables), 8)
  expect_true(all(vapply(p$filtered, function(f) f$method, "") == "combined"))
  expect_true(all(vapply(p$filtered, function(f) abs(sum(f$steps$pct) - 100) < 1e-9, TRUE)))
})

test_that("planted truth (a): the reagent signal is flagged by the combined test", {
  p <- toy_project("filter")
  expect_true(all(vapply(p$filtered, function(f) "Ralstonia" %in% f$removed, TRUE)))
})

test_that("planted truth (b): the control-dominant but sample-like genus is kept", {
  p <- toy_project("filter")
  expect_false(any(vapply(p$filtered, function(f) "Acinetobacter" %in% f$removed, TRUE)))
})

test_that("classifier B leaves Bradyrhizobium at family level, so the genus rule misses it", {
  p <- toy_project("filter")
  expect_true(p$filtered$short_A_R1$steps$reads[p$filtered$short_A_R1$steps$step == "removed genera"] > 0)
  expect_equal(p$filtered$short_B_R1$steps$reads[p$filtered$short_B_R1$steps$step == "removed genera"], 0)
})
