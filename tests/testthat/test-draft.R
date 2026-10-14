draft_run <- function(labels = NULL, report = NULL) {
  p <- toy_project("robust")
  if (!is.null(labels)) p$config$labels <- labels
  if (!is.null(report)) p$config$report <- report
  d <- tempfile("draft"); dir.create(d)
  cs_write(p, d)
  cs_figures(p, dir = file.path(d, "figures"), verify = FALSE)
  list(p = p, d = d, src = cs_draft_source(p, d))
}

test_that("every token names a finding and every figure line a written figure", {
  r <- draft_run()
  x <- readLines(r$src, encoding = "UTF-8")
  ids <- vapply(jsonlite::read_json(file.path(r$d, "findings.json")), `[[`, "", "id")
  tok <- unlist(regmatches(x, gregexpr("\\{\\{[^}]+\\}\\}", x)))
  tok <- sub(":[^:|]*$", "", gsub("^\\{\\{|\\}\\}$", "", tok))
  tok <- setdiff(tok, "finding")                                   # the word in the header comment
  expect_gt(length(tok), 50)
  expect_true(all(tok %in% ids), info = paste(setdiff(tok, ids), collapse = "; "))
  idx <- utils::read.csv(file.path(r$d, "figures", "figures.csv"), colClasses = c(id = "character"))
  idx$platform[is.na(idx$platform)] <- ""
  figs <- sub("^!\\[(\\d+) ?(.*)\\]$", "\\1|\\2", grep("^!\\[", x, value = TRUE))
  written <- paste(idx$id, idx$platform, sep = "|")[idx$status == "written"]
  expect_setequal(figs, written)                                     # each written figure placed once
  expect_equal(anyDuplicated(figs), 0)
  expect_true(any(grepl("<!-- Figure 11.* not drawn: no species rank", x)))
  expect_true(any(grepl("^- \\*Staphylococcus\\* among the top", x)))
  expect_true(any(grepl("{{config|decontam|short_A_R1|method}}", x, fixed = TRUE)))
  expect_match(x[2], "^title: \"Taxonomy and contaminant assessment: toy\"$")
})

test_that("labels and report details come from the config; an existing source is kept", {
  r <- draft_run(labels = list(sample = "BAL", samples = "BAL libraries", control = "blank", controls = "blanks"),
                 report = list(title = "Airway report", authors = list("A. Author", "B. Author")))
  x <- readLines(r$src, encoding = "UTF-8")
  expect_equal(x[2:3], c("title: \"Airway report\"", "authors: [\"A. Author\",\"B. Author\"]"))
  body <- x[!grepl("\\{\\{|^<!--|^!\\[", x)]
  expect_false(any(grepl("tissue|control", body, ignore.case = TRUE)))
  expect_true(any(grepl("BAL libraries", x)) && any(grepl("blanks", x)))
  writeLines("edited", r$src)
  expect_error(cs_draft_source(r$p, r$d), "exists and may have been edited")
  expect_equal(readLines(r$src), "edited")
  expect_error(cs_draft_source(r$p, tempdir(), figures = tempfile()), "run cs_figures first")
})

test_that("contamscope-draft builds the toy skeleton", {
  uv <- Sys.which("uv")
  skip_if(!nzchar(uv), "uv not installed")
  proj <- normalizePath(test_path("..", "..", "inst", "report"), mustWork = FALSE)
  skip_if(!dir.exists(proj), "report tools not found")
  r <- draft_run()
  out <- suppressWarnings(system2(uv, c("run", "--quiet", "--project", shQuote(proj), "contamscope-draft", shQuote(r$src)),
                                  stdout = TRUE, stderr = TRUE))
  expect_null(attr(out, "status"), info = paste(out, collapse = "\n"))
  expect_true(file.exists(file.path(r$d, "report_round1.docx")))
  expect_true(file.exists(file.path(r$d, "report_round1_draft_log.md")))
})
