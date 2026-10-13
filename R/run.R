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

# The command that runs the Python verifiers: config verify$python, else uv with pandas, else python
.verify_cmd <- function(cfg) {
  py <- unlist(cfg$verify$python) %||% (if (nzchar(Sys.which("uv"))) "uv run --with pandas python" else "python")
  if (length(py) > 1 || file.exists(py)) as.character(py) else strsplit(py, " ", fixed = TRUE)[[1]]
}

cs_verify <- function(project, dir) {
  parts <- .verify_cmd(project$config)
  script <- system.file("verify", "verify.py", package = "contamscope", mustWork = TRUE)
  res <- file.path(dir, "verify_results.csv")
  if (file.exists(res)) file.remove(res)
  log <- tryCatch(
    suppressWarnings(system2(parts[1], c(parts[-1], shQuote(script), shQuote(dir)), stdout = TRUE, stderr = TRUE)),
    error = function(e) conditionMessage(e))
  writeLines(log, file.path(dir, "verify_log.txt"))
  run_log <- function(line) cat(line, "\n", sep = "", file = file.path(dir, "run_log.txt"), append = TRUE)
  if (!file.exists(res)) {
    fpath <- file.path(dir, "findings.json")
    fj <- jsonlite::read_json(fpath)
    for (i in seq_along(fj)) fj[[i]]["verified"] <- list(NULL)
    jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
    last <- utils::tail(log[nzchar(log)], 1)
    run_log("verification: did not run (see verify_log.txt)")
    warning("cs_verify: the verification did not run (see verify_log.txt)",
            if (length(last)) paste0(": ", last), call. = FALSE)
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
  jsonlite::write_json(fj, fpath, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null")
  message(sprintf("cs_verify: %d of %d checks passed", sum(v$pass), nrow(v)))
  run_log(paste0(sprintf("verification: %d of %d checks passed", sum(v$pass), nrow(v)),
                 if (any(!v$pass)) paste0("; failed: ", paste(v$id[!v$pass], collapse = "; "))))
  if (any(!v$pass)) warning("cs_verify: failed checks: ", paste(v$id[!v$pass], collapse = "; "), call. = FALSE)
  project$verify <- v
  project
}
