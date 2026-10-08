`%||%` <- function(a, b) if (is.null(a)) b else a

# Missing-value spellings used by pipelines ("", "NA", "nan", "Unknown", "<rank>_none") become NA.
.clean_names <- function(x) {
  x <- trimws(as.character(x))
  x[!is.na(x) & (!nzchar(x) | x %in% c("NA", "nan", "NaN", "Unknown", "unknown") | grepl("_none$", x))] <- NA
  x
}
