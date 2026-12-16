#' Ranks of every contamscope lineage table
CS_RANKS <- c("domain", "phylum", "class", "order", "family", "genus", "species")

#' Standard table: counts (features x libraries) plus a seven-rank lineage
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

cs_meta <- function(tab, what) attr(tab, what, exact = TRUE)

cs_rows <- function(tab, keep) {
  tab$counts <- tab$counts[keep, , drop = FALSE]
  tab$lineage <- tab$lineage[keep, , drop = FALSE]
  tab
}

cs_cols <- function(tab, cols) {
  tab$counts <- tab$counts[, cols, drop = FALSE]
  tab
}

# Sum rows that share the full lineage (e.g. ASVs with the same taxonomy)
cs_collapse <- function(tab) {
  key <- do.call(paste, c(unname(as.list(tab$lineage)), sep = ";"))
  m <- rowsum(tab$counts, key, reorder = FALSE)
  li <- tab$lineage[match(rownames(m), key), , drop = FALSE]
  rownames(li) <- rownames(m)
  tab$counts <- m
  tab$lineage <- li
  tab
}

# Counts aggregated to one rank for the given libraries; taxa absent from all of them are dropped
cs_rank <- function(tab, rank = "genus", libs = colnames(tab$counts)) {
  key <- if (identical(rank, "asv")) rownames(tab$counts) else tab$lineage[[rank]]
  ok <- !is.na(key)
  m <- rowsum(tab$counts[ok, libs, drop = FALSE], key[ok])
  m[rowSums(m) > 0, , drop = FALSE]
}

cs_rel <- function(m) sweep(m, 2, pmax(colSums(m), 1), "/")
