test_that("the independent re-computation agrees with the engine on the toy dataset", {
  skip_if_not(has_py(), "no uv, and no python with pandas")
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csver"), verify = TRUE, permutations = 99)))
  expect_gt(nrow(p$verify), 100)
  expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  for (id in names(p$filtered)) {
    for (st in p$filtered[[id]]$steps$step) expect_true(sprintf("%s|steps|%s|pct", id, st) %in% p$verify$id, info = st)
    expect_true(sprintf("%s|steps|sum_pct", id) %in% p$verify$id, info = id)
  }
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  checked <- Filter(function(f) !is.null(f$verified), fj)
  expect_true(all(vapply(checked, function(f) isTRUE(f$verified), TRUE)))
  log <- readLines(file.path(p$out_dir, "run_log.txt"))
  expect_true(any(log == sprintf("verification: %d of %d checks passed", nrow(p$verify), nrow(p$verify))))
})

test_that("a tampered finding is caught", {
  skip_if_not(has_py(), "no uv, and no python with pandas")
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("cstamp"), verify = FALSE, permutations = 99)))
  fpath <- file.path(p$out_dir, "findings.json")
  fj <- jsonlite::read_json(fpath)
  k <- which(vapply(fj, `[[`, "", "id") == "short_A_R1|High|libraries")
  fj[[k]]$value <- 999
  k <- which(vapply(fj, `[[`, "", "id") == "short_A_R1|steps|decontam|pct")
  fj[[k]]$value <- fj[[k]]$value + 1
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  p <- suppressMessages(suppressWarnings(cs_verify(p, p$out_dir)))
  expect_false(p$verify$pass[p$verify$id == "short_A_R1|High|libraries"])
  expect_false(p$verify$pass[p$verify$id == "short_A_R1|steps|decontam|pct"])
  expect_false(p$verify$pass[p$verify$id == "short_A_R1|steps|sum_pct"])
  log <- readLines(file.path(p$out_dir, "run_log.txt"))
  expect_true(any(grepl("^verification: [0-9]+ of [0-9]+ checks passed; failed: .*short_A_R1[|]High[|]libraries", log)))
  expect_true(p$verify$pass[p$verify$id == "short_A_R2|steps|sum_pct"])
})

test_that("a missing interpreter gives a warning, not an error, and leaves the project unverified", {
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csmiss"), verify = FALSE, permutations = 99)))
  p$config$verify$python <- "nonexistent_py_xyz"
  expect_warning(p2 <- cs_verify(p, p$out_dir), "did not run.*not found")
  expect_null(p2$verify)
  expect_true(any(grepl("^verification: did not run", readLines(file.path(p$out_dir, "run_log.txt")))))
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
  expect_warning(cs_verify(p, p$out_dir), "did not run.*not found")
  expect_false(file.exists(res))
  fj <- jsonlite::read_json(fpath)
  expect_false(any(vapply(fj, function(f) is.logical(f$verified) && !is.null(f$verified) && !is.na(f$verified), TRUE)))
})

# minimal hand-built output directory in the formats cs_write produces; groups A and B, method "prevalence".
# B's only reads have no genus, so B has libraries but no genera; with a_genus = FALSE so do A's.
make_nogenus_dir <- function(a_genus) {
  d <- tempfile("csnogen"); st <- file.path(d, "standard"); dir.create(st, recursive = TRUE)
  wtsv <- function(x, f) utils::write.table(x, file.path(st, f), sep = "	", quote = FALSE, row.names = FALSE, na = "")
  wtsv(data.frame(sample_code = c("a1", "a2", "b1"), group = c("A", "A", "B"), is_control = FALSE,
                  patient = c("p1", "p2", "p3"), batch = "1", dna_conc = 1), "samples.tsv")
  jsonlite::write_json(list(groups = I(c("A", "B")), min_reads_taxon = 1, min_lib_reads = 1, remove_genera = I(character(0)),
                            high_load = 0.5, top_n = 5, enrichment_fold = 2, fold_change = 2, seed = 1,
                            methods = list(x = "prevalence")),
                       file.path(st, "params.json"), auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  wtsv(data.frame(feature = c("f1", "f2"), a1 = c(10, 0), a2 = c(10, 0), b1 = c(0, 5)), "x_counts.tsv")
  wtsv(data.frame(feature = c("f1", "f2"), domain = "Bacteria", phylum = "P", class = "C", order = "O", family = "F",
                  genus = c(if (a_genus) "G1" else "", ""), species = c(if (a_genus) "G1 s" else "", "")), "x_lineage.tsv")
  writeLines(character(0), file.path(st, "x_removed.txt"))
  f <- function(id, value) list(id = id, value = value)
  fj <- if (a_genus) list(f("x|A|libraries", 2), f("x|A|genera", 1), f("x|A|top_genus", "G1"), f("x|A|top_genus_pct", 100))
        else list(f("x|A|libraries", 2), f("x|A|genera", 0))
  fj <- c(fj, list(f("x|B|libraries", 1), f("x|B|genera", 0)))
  jsonlite::write_json(fj, file.path(d, "findings.json"), auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  d
}

test_that("verify.py reports only findings that exist (a group with libraries but no genera)", {
  skip_if_not(has_py(), "no uv, and no python with pandas")
  for (a_genus in c(TRUE, FALSE)) {
    d <- make_nogenus_dir(a_genus)
    p <- suppressMessages(suppressWarnings(cs_verify(list(config = list(verify = list())), d)))
    expect_false(is.null(p$verify))
    expect_false("x|B|top_genus" %in% p$verify$id)
    expect_false("x|B|top_genus_pct" %in% p$verify$id)
    expect_equal("x|A|top_genus" %in% p$verify$id, a_genus)
    expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  }
})

test_that("the default verifier command ignores a pyproject.toml in the working directory", {
  skip_if(!nzchar(Sys.which("uv")), "uv is not installed")
  proj <- withr::local_tempdir()
  writeLines(c("[project]", 'name = "userproj"', 'version = "0"', 'requires-python = ">=3.10"',
               'dependencies = ["userproj-missing @ file:///nonexistent/userproj_missing-0-py3-none-any.whl"]'),
             file.path(proj, "pyproject.toml"))
  script <- file.path(proj, "ok.py")
  writeLines(c("import pandas", 'print("PANDAS OK")'), script)
  withr::local_dir(proj)
  parts <- .verify_cmd(list())
  log <- suppressWarnings(system2(parts[1], c(parts[-1], shQuote(script)), stdout = TRUE, stderr = TRUE))
  expect_true("PANDAS OK" %in% log, info = paste(log, collapse = "\n"))
  expect_setequal(list.files(proj, all.files = TRUE, no.. = TRUE), c("ok.py", "pyproject.toml"))
})

test_that("verify$required stops when the verification cannot run, after clearing the flags", {
  p <- suppressMessages(suppressWarnings(cs_run(toy_config(), out_dir = tempfile("csreq"), verify = FALSE, permutations = 99)))
  fpath <- file.path(p$out_dir, "findings.json")
  fj <- jsonlite::read_json(fpath); fj[[1]]$verified <- TRUE
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  p$config$verify <- list(python = "nonexistent_py_xyz", required = TRUE)
  expect_error(cs_verify(p, p$out_dir), "VERIFICATION SKIPPED.*not found")
  expect_null(jsonlite::read_json(fpath)[[1]]$verified)
  expect_false(any(grepl('"verified": {}', readLines(fpath), fixed = TRUE)))   # null, which the draft reads as unchecked
  expect_true(any(grepl("^verification: did not run", readLines(file.path(p$out_dir, "run_log.txt")))))
  p$config$verify$required <- FALSE
  expect_warning(cs_verify(p, p$out_dir), "VERIFICATION SKIPPED.*not found")
})
