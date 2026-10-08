has_py <- function() nzchar(Sys.which("uv")) || nzchar(Sys.which("python"))

test_that("the independent re-computation agrees with the engine on the toy dataset", {
  skip_if_not(has_py(), "no Python available")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csver"), verify = TRUE, permutations = 99))
  expect_gt(nrow(p$verify), 100)
  expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  checked <- Filter(function(f) !is.null(f$verified), fj)
  expect_true(all(vapply(checked, function(f) isTRUE(f$verified), TRUE)))
})

test_that("a tampered finding is caught", {
  skip_if_not(has_py(), "no Python available")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = tempfile("cstamp"), verify = FALSE, permutations = 99))
  fpath <- file.path(p$out_dir, "findings.json")
  fj <- jsonlite::read_json(fpath)
  k <- which(vapply(fj, `[[`, "", "id") == "short_A_R1|High|libraries")
  fj[[k]]$value <- 999
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  p <- suppressWarnings(cs_verify(p, p$out_dir))
  expect_false(p$verify$pass[p$verify$id == "short_A_R1|High|libraries"])
})
