.STD_COLS <- c("patient", "batch", "run", "control_type", "site")

#' Read the sample sheet
#'
#' @param cfg A configuration from [cs_config()].
#' @return Data frame with one row per library and the columns `sample_code`, `is_control` (logical), `group` (a
#'   factor with the levels of `cfg$groups`; controls and groups not listed are `NA`), `patient`, `batch`, `run`,
#'   `control_type`, `site` (character, `NA` when not mapped in `columns`) and `dna_conc` (numeric), followed by
#'   any extra columns of the sheet; parsing notes in `attr(, "notes")`.
#' @export
cs_sample_sheet <- function(cfg) {
  path <- cs_path(cfg, cfg$sample_sheet)
  x <- .read_tsv(path, what = "sample sheet", na = c("", "NA", "N/A", "Unknown", "unknown"))
  col <- cfg$columns
  pick <- function(k) {
    if (is.null(col[[k]])) return(NULL)
    if (!col[[k]] %in% names(x)) stop("sample sheet: column '", col[[k]], "' (", k, ") not found in ", path)
    x[[col[[k]]]]
  }
  s <- data.frame(sample_code = as.character(pick("sample_code")), stringsAsFactors = FALSE)
  s$is_control <- toupper(trimws(as.character(pick("is_control")))) %in% c("TRUE", "T", "YES", "Y", "1")
  g <- as.character(pick("group"))
  odd <- g[!is.na(g) & !g %in% cfg$groups & !s$is_control]
  if (length(odd)) attr(s, "notes") <- sprintf("%d sample-sheet libraries have a group not listed under groups: %s",
                                               length(odd), paste(utils::head(sort(unique(odd)), 5), collapse = ", "))
  g[!g %in% cfg$groups | s$is_control] <- NA
  s$group <- factor(g, levels = cfg$groups)
  for (k in .STD_COLS) { v <- pick(k); s[[k]] <- if (is.null(v)) NA_character_ else as.character(v) }
  d <- pick("dna_conc")
  s$dna_conc <- if (is.null(d)) NA_real_ else suppressWarnings(as.numeric(d))
  dup <- unique(s$sample_code[duplicated(s$sample_code)])
  if (length(dup)) stop("sample sheet: duplicated sample codes: ", paste(utils::head(dup, 5), collapse = ", "))
  extra <- x[, setdiff(names(x), c(unlist(col), names(s))), drop = FALSE]
  out <- cbind(s, extra)
  attr(out, "notes") <- attr(s, "notes")
  out
}

.align_samples <- function(tab, samples, id) {
  codes <- samples$sample_code
  have <- intersect(codes, colnames(tab$counts))
  if (!length(have))
    stop("cs_read: no library of ", id, " matches the sample sheet (first output columns: ",
         paste(utils::head(colnames(tab$counts), 3), collapse = ", "), ")")
  extra <- setdiff(colnames(tab$counts), codes)
  miss <- setdiff(codes, colnames(tab$counts))
  tab <- cs_cols(tab, have)
  notes <- character(0)
  if (length(extra)) notes <- c(notes, sprintf("%s: %d libraries not in the sample sheet were ignored", id, length(extra)))
  if (length(miss)) notes <- c(notes, sprintf("%s: %d sample-sheet libraries are absent from this output", id, length(miss)))
  attr(tab, "notes") <- notes
  tab
}

#' Read every classification of a project
#'
#' First step of [cs_run()]: reads the sample sheet and each classification's output through its adapter.
#' It stops if no classification output is found.
#'
#' @param config Path to `contamscope.yml`, or a configuration from [cs_config()].
#' @return A `cs_project`: a list with `config`, `samples`, `tables` (one [cs_table()] per classification, named by
#'   its `id`), `pending` (ids of the classifications whose output was not found) and `notes`.
#' @export
#' @examples
#' p <- cs_read(system.file("extdata", "toy", "contamscope.yml", package = "contamscope"))
#' names(p$tables)
cs_read <- function(config) {
  cfg <- if (is.character(config)) cs_config(config) else config
  samples <- cs_sample_sheet(cfg)
  ad <- cs_adapters()
  tables <- list(); pending <- character(0); notes <- attr(samples, "notes") %||% character(0)
  attr(samples, "notes") <- NULL
  for (x in cfg$classifications) {
    if (!x$adapter %in% names(ad))
      stop("cs_read: unknown adapter '", x$adapter, "' for ", x$id, " (known: ", paste(names(ad), collapse = ", "), ")")
    if (!length(Sys.glob(cs_path(cfg, x$path)))) {                  # a path or a glob
      pending <- c(pending, x$id)
      notes <- c(notes, sprintf("%s: output not found (%s) - shown as pending", x$id, x$path))
      next
    }
    tab <- .align_samples(ad[[x$adapter]](x, cfg), samples, x$id)
    dec <- attr(tab, "decontaminated")
    if (!is.null(dec)) attr(tab, "decontaminated") <- .align_samples(dec, samples, x$id)
    for (k in c("id", "platform", "classifier", "reference")) attr(tab, k) <- x[[k]]
    notes <- c(notes, attr(tab, "notes"))
    if (length(attr(tab, "adapter_notes"))) notes <- c(notes, paste0(x$id, ": ", attr(tab, "adapter_notes")))
    if (identical(attr(tab, "units"), "relative"))
      notes <- c(notes, sprintf("%s: relative abundances, scaled to parts per million; the read thresholds apply to parts per million and rarefaction is skipped", x$id))
    tables[[x$id]] <- tab
  }
  if (!length(tables)) stop("cs_read: no classification output was found")
  structure(list(config = cfg, samples = samples, tables = tables, pending = pending, notes = notes),
            class = "cs_project")
}
