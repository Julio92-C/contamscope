#' Run the whole analysis
#'
#' [cs_read()], [cs_check()], [cs_filter()], [cs_decontam()], [cs_summary()], [cs_robust()] and [cs_confound()],
#' then [cs_write()] into `<out_dir>/<date>_<project>`, then the independent verification. Figures and the report
#' skeleton are separate steps ([cs_figures()], [cs_draft_source()]).
#'
#' @param config Path to `contamscope.yml`, or a configuration from [cs_config()].
#' @param out_dir Output folder; defaults to the configuration's `out_dir`.
#' @param verify Run [cs_verify()].
#' @param permutations Number of permutations for [cs_confound()].
#' @return The `cs_project`, invisibly, with `out_dir` set (and `verify` when the verification ran).
#' @export
#' @examples
#' \donttest{
#' cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
#' p <- cs_run(cfg, out_dir = tempdir(), verify = FALSE, permutations = 99)
#' list.files(p$out_dir)
#' }
cs_run <- function(config, out_dir = NULL, verify = TRUE, permutations = 999) {
  p <- cs_check(cs_read(config))
  p <- cs_filter(p); p <- cs_decontam(p); p <- cs_summary(p); p <- cs_robust(p)
  p <- cs_confound(p, permutations = permutations)
  base <- out_dir %||% cs_path(p$config, p$config$out_dir)
  p$out_dir <- file.path(base, paste0(format(Sys.Date()), "_", p$config$project))
  cs_write(p, p$out_dir)
  if (verify) p <- cs_verify(p, p$out_dir)
  invisible(p)
}

# The command that runs the Python verifiers: config verify$python, else uv with pandas (--no-project: a pyproject.toml
# in the working directory is not used), else python
.verify_cmd <- function(cfg) {
  py <- unlist(cfg$verify$python) %||% (if (nzchar(Sys.which("uv"))) "uv run --no-project --with pandas python" else "python")
  if (length(py) > 1 || file.exists(py)) as.character(py) else strsplit(py, " ", fixed = TRUE)[[1]]
}

# Runs a verifier script and returns its output lines. A missing program gives the same message on every platform
# (system2's own error differs between Windows and Unix)
.run_verifier <- function(parts, script, args) {
  if (!nzchar(Sys.which(parts[1]))) return(sprintf("'%s' not found", parts[1]))
  tryCatch(
    suppressWarnings(system2(parts[1], c(parts[-1], shQuote(script), shQuote(args)), stdout = TRUE, stderr = TRUE)),
    error = function(e) conditionMessage(e))
}

#' Verify the outputs independently
#'
#' Recomputes the written tables in Python (pandas), separately from the R code, and compares. Uses the
#' configuration's `verify$python`, else `uv run --no-project --with pandas python` when `uv` is installed, else `python`. Writes
#' `verify_results.csv` and `verify_log.txt` to `dir`, sets each finding's `verified` flag in `findings.json` and
#' adds a line to `run_log.txt`.
#'
#' @param project A `cs_project` whose outputs were written by [cs_write()].
#' @param dir The output folder.
#' @return `project` with `project$verify` (one row per check); warns if any check fails. When the verification
#'   does not run, it warns and returns `project` unchanged, or stops if the configuration has
#'   `verify: {required: true}` (the tables are already written).
#' @export
cs_verify <- function(project, dir) {
  parts <- .verify_cmd(project$config)
  script <- system.file("verify", "verify.py", package = "contamscope", mustWork = TRUE)
  res <- file.path(dir, "verify_results.csv")
  if (file.exists(res)) file.remove(res)
  log <- .run_verifier(parts, script, dir)
  writeLines(log, file.path(dir, "verify_log.txt"))
  run_log <- function(line) cat(line, "\n", sep = "", file = file.path(dir, "run_log.txt"), append = TRUE)
  if (!file.exists(res)) {
    fpath <- file.path(dir, "findings.json")
    fj <- jsonlite::read_json(fpath)
    for (i in seq_along(fj)) fj[[i]]["verified"] <- list(NULL)
    jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null", null = "null")
    last <- utils::tail(log[nzchar(log)], 1)
    run_log("verification: did not run (see verify_log.txt)")
    msg <- paste0("cs_verify: VERIFICATION SKIPPED - the verification did not run, so no finding is verified (see ",
                  "verify_log.txt)", if (length(last)) paste0(": ", last))
    if (isTRUE(project$config$verify$required)) stop(msg, call. = FALSE)
    warning(msg, call. = FALSE)
    return(project)
  }
  v <- utils::read.csv(res, stringsAsFactors = FALSE)
  v$pass <- as.logical(v$pass)
  fpath <- file.path(dir, "findings.json")
  fj <- jsonlite::read_json(fpath)
  for (i in seq_along(fj)) {
    k <- match(fj[[i]]$id, v$id)
    fj[[i]]$verified <- if (is.na(k)) NA else v$pass[k]
  }
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null", null = "null")
  message(sprintf("cs_verify: %d of %d checks passed", sum(v$pass), nrow(v)))
  run_log(paste0(sprintf("verification: %d of %d checks passed", sum(v$pass), nrow(v)),
                 if (any(!v$pass)) paste0("; failed: ", paste(v$id[!v$pass], collapse = "; "))))
  if (any(!v$pass)) warning("cs_verify: failed checks: ", paste(v$id[!v$pass], collapse = "; "), call. = FALSE)
  project$verify <- v
  project
}
