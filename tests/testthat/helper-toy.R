# TRUE when the default verifier command can run: uv, or a python that has pandas
has_py <- function() {
  if (nzchar(Sys.which("uv"))) return(TRUE)
  if (!nzchar(Sys.which("python"))) return(FALSE)
  identical(suppressWarnings(system2("python", c("-c", shQuote("import pandas")), stdout = FALSE, stderr = FALSE)), 0L)
}

.toy_cache <- new.env()
toy_config <- function() system.file("extdata", "toy", "contamscope.yml", package = "contamscope", mustWork = TRUE)
toy_project <- function(stage = c("filter", "decontam", "summary", "robust", "confound")) {
  stage <- match.arg(stage)
  if (!is.null(.toy_cache[[stage]])) return(.toy_cache[[stage]])
  steps <- list(filter = function(p) cs_filter(suppressWarnings(cs_check(cs_read(toy_config())))),
                decontam = function(p) cs_decontam(p), summary = function(p) cs_summary(p),
                robust = function(p) cs_robust(p), confound = function(p) cs_confound(p, permutations = 99))
  order <- names(steps)
  p <- NULL
  for (s in order[seq_len(match(stage, order))]) {
    p <- if (!is.null(.toy_cache[[s]])) .toy_cache[[s]] else (.toy_cache[[s]] <- steps[[s]](p))
  }
  p
}
