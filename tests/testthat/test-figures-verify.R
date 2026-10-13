has_py <- function() nzchar(Sys.which("uv")) || nzchar(Sys.which("python"))

test_that("cs_figures after cs_run writes stage-1 figures and passes the independent check", {
  skip_if_not(has_py(), "no Python available")
  out <- tempfile("csfig")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  expect_message(idx <- cs_figures(p, stage = 1), "figure check: \\d+ of \\d+ checks passed")
  fd <- file.path(p$out_dir, "figures")
  w <- idx[idx$status == "written", ]
  expect_equal(nrow(w), 14)
  for (f in c(w$file, w$data_file, "palette.csv", "figures.csv", "verify_figures.csv")) expect_true(file.exists(file.path(fd, f)), info = f)
  expect_true(all(file.size(file.path(fd, w$file)) > 10000))
  v <- utils::read.csv(file.path(fd, "verify_figures.csv"), stringsAsFactors = FALSE)
  expect_true(all(as.logical(v$pass)))
  expect_true(any(grepl("^04_", v$id)) && any(grepl("^05_", v$id)) && any(grepl("^07_", v$id)))
  expect_true(any(grepl("^figure check: ", readLines(file.path(p$out_dir, "run_log.txt")))))
})

test_that("the figure check fails when a plotted number is changed", {
  skip_if_not(has_py(), "no Python available")
  out <- tempfile("csfig")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  suppressMessages(cs_figures(p, stage = 1))
  fd <- file.path(p$out_dir, "figures")
  f <- file.path(fd, "05_top_genera_Short-read_data.csv")
  x <- utils::read.csv(f, stringsAsFactors = FALSE); x$pct[1] <- x$pct[1] + 1
  utils::write.csv(x, f, row.names = FALSE)
  expect_warning(.verify_figures(p, fd), "failed")
})

test_that("the figure check is skipped without a cs_run output folder", {
  p <- toy_project("summary")
  d <- tempfile("figs"); dir.create(d)
  expect_message(cs_figures(p, dir = d, stage = 1), "figure check skipped")
})

test_that("the figure check fails when a group, a classification or a step is missing from the data", {
  skip_if_not(has_py(), "no Python available")
  out <- tempfile("csfig")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  suppressMessages(cs_figures(p, stage = 1))
  fd <- file.path(p$out_dir, "figures")
  drop <- function(file, keep) {
    f <- file.path(fd, file); x <- utils::read.csv(f, stringsAsFactors = FALSE)
    utils::write.csv(x[keep(x), ], f, row.names = FALSE)
  }
  drop("05_top_genera_Short-read_data.csv", function(x) x$group != x$group[1])   # a group gone
  expect_warning(.verify_figures(p, fd), "05[|]classification_group[|]present")
  suppressMessages(cs_figures(p, stage = 1))
  drop("04_reads_removed_Short-read_data.csv", function(x) x$classification != x$classification[1])
  expect_warning(.verify_figures(p, fd), "04[|]classifications[|]present")
  suppressMessages(cs_figures(p, stage = 1))
  drop("04_reads_removed_Short-read_data.csv", function(x) x$step != x$step[1])
  expect_warning(.verify_figures(p, fd), "steps[|]present")
  suppressMessages(cs_figures(p, stage = 1))
  drop("07_core_heatmap_Short-read_data.csv", function(x) x$group != x$group[1])
  expect_warning(.verify_figures(p, fd), "rows[|]present")
})
