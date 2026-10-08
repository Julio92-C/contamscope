has_py <- function() nzchar(Sys.which("uv")) || nzchar(Sys.which("python"))

test_that("the independent re-computation agrees with the engine on the toy dataset", {
  skip_if_not(has_py(), "no Python available")
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csver"), verify = TRUE, permutations = 99)))
  expect_gt(nrow(p$verify), 100)
  expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  checked <- Filter(function(f) !is.null(f$verified), fj)
  expect_true(all(vapply(checked, function(f) isTRUE(f$verified), TRUE)))
})

test_that("a tampered finding is caught", {
  skip_if_not(has_py(), "no Python available")
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("cstamp"), verify = FALSE, permutations = 99)))
  fpath <- file.path(p$out_dir, "findings.json")
  fj <- jsonlite::read_json(fpath)
  k <- which(vapply(fj, `[[`, "", "id") == "short_A_R1|High|libraries")
  fj[[k]]$value <- 999
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  p <- suppressMessages(suppressWarnings(cs_verify(p, p$out_dir)))
  expect_false(p$verify$pass[p$verify$id == "short_A_R1|High|libraries"])
})

test_that("a missing interpreter gives a warning, not an error, and leaves the project unverified", {
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csmiss"), verify = FALSE, permutations = 99)))
  p$config$verify$python <- "nonexistent_py_xyz"
  expect_warning(p2 <- cs_verify(p, p$out_dir), "did not run")
  expect_null(p2$verify)
  expect_true(file.exists(file.path(p$out_dir, "verify_log.txt")))
})

test_that("stale verification results and flags do not survive a run that did not verify", {
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csstale"), verify = FALSE, permutations = 99)))
  res <- file.path(p$out_dir, "verify_results.csv")
  writeLines(c("id,independent,pipeline,pass", "x,1,1,TRUE"), res)
  fpath <- file.path(p$out_dir, "findings.json")
  fj <- jsonlite::read_json(fpath)
  fj[[1]]$verified <- TRUE
  fj[[2]]$verified <- FALSE
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  p$config$verify$python <- "nonexistent_py_xyz"
  expect_warning(cs_verify(p, p$out_dir), "did not run")
  expect_false(file.exists(res))
  fj <- jsonlite::read_json(fpath)
  expect_false(any(vapply(fj, function(f) is.logical(f$verified) && !is.null(f$verified) && !is.na(f$verified), TRUE)))
})
