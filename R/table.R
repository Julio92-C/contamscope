#' Taxonomic ranks of a contamscope lineage table
#'
#' @format A character vector of the seven ranks, from `"domain"` to `"species"`.
#' @export
CS_RANKS <- c("domain", "phylum", "class", "order", "family", "genus", "species")

#' The standard contamscope table
#'
#' Every adapter returns this format: a count matrix (features x libraries) and a lineage table with one column
#' per rank in [CS_RANKS]. Names are cleaned (placeholders such as empty strings, `"NA"`, `"nan"`, `"NaN"`,
#' `"Unknown"` and `"unknown"`, and names ending in `_none`, become missing), ranks absent from `lineage` are filled with missing values, and a missing domain
#' becomes `"unassigned"`.
#'
#' `cs_meta()` reads one attribute; `cs_rows()` keeps features; `cs_cols()` keeps libraries; `cs_collapse()` sums
#' features that share the full lineage (for example ASVs with the same taxonomy).
#'
#' @param counts Matrix or data frame of read counts, features in rows and libraries in columns. Rows without
#'   names are called `f1`, `f2`, ...
#' @param lineage Data frame with one row per feature and a column for each rank in [CS_RANKS] (column names are
#'   lower-cased).
#' @param id,platform,classifier,reference Labels stored as attributes of the table.
#' @param tab A `cs_table`.
#' @param what Name of the attribute: `"id"`, `"platform"`, `"classifier"`, `"reference"` or `"notes"`.
#' @param keep Row index (logical, numeric or names) of the features to keep.
#' @param cols Column index of the libraries to keep.
#' @return A `cs_table`: a list with `counts` (numeric matrix) and `lineage` (data frame); `cs_meta()` returns the
#'   attribute value.
#' @export
cs_table <- function(counts, lineage, id = "table", platform = NA_character_,
                     classifier = NA_character_, reference = NA_character_) {
  counts <- as.matrix(counts)
  storage.mode(counts) <- "double"
  if (is.null(rownames(counts))) rownames(counts) <- paste0("f", seq_len(nrow(counts)))
  lineage <- as.data.frame(lineage, stringsAsFactors = FALSE)
  names(lineage) <- tolower(names(lineage))
  if (nrow(lineage) != nrow(counts))
    stop("cs_table: counts has ", nrow(counts), " rows but the lineage has ", nrow(lineage), " (different lengths)")
  for (r in setdiff(CS_RANKS, names(lineage))) lineage[[r]] <- NA_character_
  lineage <- lineage[, CS_RANKS, drop = FALSE]
  lineage[] <- lapply(lineage, .clean_names)
  lineage$domain[is.na(lineage$domain)] <- "unassigned"
  rownames(lineage) <- rownames(counts)
  structure(list(counts = counts, lineage = lineage), class = "cs_table",
            id = id, platform = platform, classifier = classifier, reference = reference)
}

#' @rdname cs_table
#' @export
cs_meta <- function(tab, what) attr(tab, what, exact = TRUE)

#' @rdname cs_table
#' @export
cs_rows <- function(tab, keep) {
  tab$counts <- tab$counts[keep, , drop = FALSE]
  tab$lineage <- tab$lineage[keep, , drop = FALSE]
  tab
}

#' @rdname cs_table
#' @export
cs_cols <- function(tab, cols) {
  tab$counts <- tab$counts[, cols, drop = FALSE]
  tab
}

#' @rdname cs_table
#' @export
cs_collapse <- function(tab) {
  key <- do.call(paste, c(unname(as.list(tab$lineage)), sep = ";"))
  m <- rowsum(tab$counts, key, reorder = FALSE)
  li <- tab$lineage[match(rownames(m), key), , drop = FALSE]
  rownames(li) <- rownames(m)
  tab$counts <- m
  tab$lineage <- li
  tab
}

#' Counts at one rank
#'
#' @param tab A `cs_table`.
#' @param rank One of [CS_RANKS], or `"asv"` for the table's own rows.
#' @param libs Libraries (column names) to include.
#' @return Numeric matrix, taxa x `libs`. Features without a name at `rank` and taxa absent from all `libs` are dropped.
#' @export
cs_rank <- function(tab, rank = "genus", libs = colnames(tab$counts)) {
  key <- if (identical(rank, "asv")) rownames(tab$counts) else tab$lineage[[rank]]
  ok <- !is.na(key)
  m <- rowsum(tab$counts[ok, libs, drop = FALSE], key[ok])
  m[rowSums(m) > 0, , drop = FALSE]
}

#' Relative abundance per library
#'
#' @param m Numeric count matrix, taxa x libraries.
#' @return `m` with each column divided by its total; a column whose total is below one (including zero) is
#'   divided by one, so an empty column stays zero.
#' @export
cs_rel <- function(m) sweep(m, 2, pmax(colSums(m), 1), "/")

# Mean share of each taxon over the negative controls (counts, taxa x controls). A control without reads has no
# composition, so it is left out of the mean; it still counts in the control prevalence. All zero when none has reads.
.control_mean <- function(m) {
  has <- colSums(m) > 0
  if (!any(has)) return(stats::setNames(numeric(nrow(m)), rownames(m)))
  rowMeans(cs_rel(m[, has, drop = FALSE]))
}
