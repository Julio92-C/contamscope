`%||%` <- function(a, b) if (is.null(a)) b else a

# Missing-value spellings used by pipelines ("", "NA", "nan", "Unknown", "<rank>_none") become NA.
.clean_names <- function(x) {
  x <- trimws(as.character(x))
  x[!is.na(x) & (!nzchar(x) | x %in% c("NA", "nan", "NaN", "Unknown", "unknown") | grepl("_none$", x))] <- NA
  x
}

# Read a tab-separated table and fail clearly when it is missing, empty, HTML or lacks columns
.read_tsv <- function(path, required = character(0), what = "file", na = "NA") {
  if (length(path) != 1 || is.na(path) || !file.exists(path)) stop(what, " not found: ", path)
  if (file.info(path)$size == 0) stop(what, " is empty: ", path)
  first <- readLines(path, n = 1, warn = FALSE)
  if (grepl("^\\s*<", first)) stop(what, " looks like HTML, not a table (a failed download?): ", path)
  x <- utils::read.delim(path, check.names = FALSE, stringsAsFactors = FALSE, quote = "",
                         comment.char = "", na.strings = na)
  miss <- setdiff(required, names(x))
  if (length(miss)) stop(what, " lacks column(s) ", paste(miss, collapse = ", "), ": ", path)
  if (!nrow(x)) stop(what, " has no rows: ", path)
  x
}

.glob1 <- function(path) { f <- Sys.glob(path); if (length(f)) f[1] else path }

# "d__Bacteria;p__X;..." or "Bacteria;X;..." -> data.frame with one column per rank
.split_lineage <- function(s, ranks = CS_RANKS) {
  parts <- strsplit(ifelse(is.na(s), "", as.character(s)), ";", fixed = TRUE)
  out <- t(vapply(parts, function(p) {
    p <- sub("^[a-z]__", "", trimws(p))
    c(p, rep(NA_character_, length(ranks)))[seq_along(ranks)]
  }, character(length(ranks))))
  colnames(out) <- ranks
  as.data.frame(out, stringsAsFactors = FALSE)
}

# One column per patient, holding that patient's libraries reduced to a single profile. A library
# whose patient is unknown becomes its own column, so it still counts once instead of being dropped.
# Reducing within the patient first is what stops the most-sequenced people from carrying a group
# mean: a cohort of 137 libraries from 32 patients can hold 42% of its libraries in five patients.
.pat_key <- function(libs, pat) ifelse(is.na(pat), paste0(".lib:", libs), paste0("p:", pat))

# Sort labels that end in a number by that number, so CTRL2 comes before CTRL10 (plain sort does not).
.nat_sort <- function(x) {
  n <- suppressWarnings(as.numeric(sub("^.*?([0-9]+)$", "\\1", x)))
  stem <- ifelse(is.na(n), x, sub("[0-9]+$", "", x))
  x[order(stem, ifelse(is.na(n), 0, n), x)]
}

.by_patient <- function(m, libs, pat, how = c("mean", "sum")) {
  how <- match.arg(how)
  f <- if (how == "mean") rowMeans else rowSums
  if (!length(libs) || !nrow(m)) return(m[, integer(0), drop = FALSE])
  key <- .pat_key(libs, pat)
  u <- unique(key)
  out <- vapply(u, function(k) f(m[, libs[key == k], drop = FALSE]), numeric(nrow(m)))
  if (!is.matrix(out)) out <- matrix(out, nrow = nrow(m))
  dimnames(out) <- list(rownames(m), u)
  out
}

# Stop plainly when a stage runs before the stage it depends on
.need <- function(project, what, fn, stage) if (is.null(project[[what]])) stop(fn, " needs ", stage, " first", call. = FALSE)

# A classification without analysis libraries cannot be summarised; cs_decontam and cs_summary stop alike
.need_libs <- function(fo, id, fn) if (!length(fo$analysis_libs))
  stop(fn, ": classification '", id, "' has no analysis libraries in any configured group", call. = FALSE)
