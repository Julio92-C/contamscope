cs_adapters <- function() list(
  generic_tsv = adapt_generic_tsv, biom = adapt_biom, ampliseq_dada2 = adapt_ampliseq_dada2,
  ampliseq_kraken2 = adapt_ampliseq_kraken2, wf16s = adapt_wf16s)

# ---- generic tab-separated table ------------------------------------------------------------------
adapt_generic_tsv <- function(x, cfg) {
  ct <- .read_tsv(cs_path(cfg, x$path), what = "counts table")
  low <- tolower(names(ct))
  rank_cols <- names(ct)[low %in% CS_RANKS]
  tax_col <- names(ct)[low == "taxonomy"]
  if (!is.null(x$lineage)) {
    li <- .read_tsv(cs_path(cfg, x$lineage), what = "lineage table")
    li <- li[match(ct[[1]], li[[1]]), -1, drop = FALSE]
  } else if (length(tax_col)) {
    li <- .split_lineage(ct[[tax_col[1]]])
  } else if (length(rank_cols)) {
    li <- ct[, rank_cols, drop = FALSE]
  } else {
    stop("generic_tsv: no lineage in ", x$path, " (give 'lineage:', a 'taxonomy' column or rank columns)")
  }
  samples <- setdiff(names(ct)[-1], c(rank_cols, tax_col))
  m <- as.matrix(ct[, samples, drop = FALSE])
  rownames(m) <- ct[[1]]
  cs_collapse(cs_table(m, li))
}

# ---- BIOM 1.0 (JSON) -------------------------------------------------------------------------------
adapt_biom <- function(x, cfg) {
  path <- cs_path(cfg, x$path)
  if (!file.exists(path)) stop("BIOM file not found: ", path)
  if (identical(readBin(path, "raw", 4), as.raw(c(0x89, 0x48, 0x44, 0x46))))
    stop("BIOM 2 (HDF5) is not supported; convert it with: biom convert -i ", basename(path),
         " -o table.tsv --to-tsv --header-key taxonomy, then use the generic_tsv adapter")
  b <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  rows <- vapply(b$rows, function(r) as.character(r$id), "")
  cols <- vapply(b$columns, function(r) as.character(r$id), "")
  m <- matrix(0, length(rows), length(cols), dimnames = list(rows, cols))
  if (identical(b$matrix_type, "sparse")) {
    for (e in b$data) m[e[[1]] + 1, e[[2]] + 1] <- e[[3]]
  } else {
    m[] <- matrix(unlist(b$data), length(rows), byrow = TRUE)
  }
  tx <- vapply(b$rows, function(r) {
    t <- r$metadata$taxonomy
    if (is.null(t)) NA_character_ else paste(unlist(t), collapse = ";")
  }, "")
  cs_collapse(cs_table(m, .split_lineage(tx)))
}

# ---- nf-core/ampliseq ---------------------------------------------------------------------------------
.asv_matrix <- function(asv) {
  m <- as.matrix(asv[, -1, drop = FALSE])
  rownames(m) <- asv$ASV_ID
  m
}

.ampliseq_dada2_table <- function(asv, tax) {
  m <- .asv_matrix(asv)
  t <- tax[match(asv$ASV_ID, tax$ASV_ID), , drop = FALSE]
  sp <- if ("Species" %in% names(t)) t$Species else if ("Species_exact" %in% names(t)) t$Species_exact else NA
  g <- .clean_names(t$Genus); sp <- .clean_names(sp)
  species <- ifelse(is.na(sp) | is.na(g), NA, ifelse(startsWith(sp, paste0(g, " ")), sp, paste(g, sp)))
  li <- data.frame(domain = t$Kingdom, phylum = t$Phylum, class = t$Class, order = t$Order, family = t$Family,
                   genus = g, species = species, stringsAsFactors = FALSE)
  li$domain[is.na(.clean_names(li$phylum))] <- "unassigned"       # kingdom-only = unassigned (mostly host)
  cs_collapse(cs_table(m, li))
}

.ampliseq_files <- function(x, cfg, default_tax) {
  base <- cs_path(cfg, x$path)
  list(base = base,
       asv = .read_tsv(file.path(base, x$asv_table %||% "dada2/ASV_table.tsv"), "ASV_ID", "ASV table"),
       taxf = .glob1(file.path(base, x$taxonomy %||% default_tax)))
}

.attach_decontaminated <- function(tab, x, files, builder) {
  if (isTRUE(x$decontaminated)) {
    dec <- .read_tsv(file.path(files$base, "decontam/decontaminated.tsv"), "ASV_ID", "decontaminated table")
    attr(tab, "decontaminated") <- builder(dec)
  }
  tab
}

adapt_ampliseq_dada2 <- function(x, cfg) {
  f <- .ampliseq_files(x, cfg, "dada2/ASV_tax_species.user.tsv")
  tax <- .read_tsv(f$taxf, c("ASV_ID", "Kingdom", "Phylum", "Class", "Order", "Family", "Genus"), "DADA2 taxonomy")
  .attach_decontaminated(.ampliseq_dada2_table(f$asv, tax), x, f, function(a) .ampliseq_dada2_table(a, tax))
}

# Lineage (D, P, C, O, F, G, S) of every taxid in a Kraken2 report, from its indentation. Needed for
# custom databases, for which ampliseq leaves the rank columns empty.
kraken2_report_lineage <- function(report) {
  x <- utils::read.delim(report, header = FALSE, quote = "", stringsAsFactors = FALSE,
                         col.names = c("pct", "clade", "direct", "rank", "taxid", "name"))
  depth <- nchar(sub("\\S.*$", "", x$name)) %/% 2
  name <- trimws(x$name)
  codes <- c("D", "P", "C", "O", "F", "G", "S")
  out <- matrix(NA_character_, nrow(x), 7, dimnames = list(as.character(x$taxid), codes))
  stack_name <- character(0); stack_rank <- character(0)
  for (i in seq_len(nrow(x))) {
    keep <- seq_len(min(depth[i], length(stack_name)))
    stack_name <- c(stack_name[keep], name[i]); stack_rank <- c(stack_rank[keep], x$rank[i])
    for (k in seq_along(stack_rank)) if (stack_rank[k] %in% codes) out[i, stack_rank[k]] <- stack_name[k]
  }
  out
}

.ampliseq_kraken2_table <- function(asv, tax, taxf) {
  m <- .asv_matrix(asv)
  t <- tax[match(asv$ASV_ID, tax$ASV_ID), , drop = FALSE]
  codes <- c("D", "P", "C", "O", "F", "G", "S")
  have <- intersect(codes, names(t))
  empty <- length(have) < 7 || all(is.na(.clean_names(unlist(t[, have, drop = FALSE]))))
  if (empty) {
    rep <- sub("\\.tsv$", ".report.txt", taxf)
    if (!file.exists(rep)) stop("Kraken2 taxonomy has no rank columns and no report to rebuild them from: ", rep)
    if (!"lowest_match" %in% names(t)) stop("Kraken2 taxonomy lacks 'lowest_match': ", taxf)
    lin <- kraken2_report_lineage(rep)
    taxid <- sub(".*\\(taxid (\\d+)\\)$", "\\1", t$lowest_match)
    li <- as.data.frame(lin[match(taxid, rownames(lin)), , drop = FALSE], stringsAsFactors = FALSE)
  } else {
    li <- as.data.frame(t[, codes], stringsAsFactors = FALSE)
  }
  names(li) <- CS_RANKS
  cs_collapse(cs_table(m, li))
}

adapt_ampliseq_kraken2 <- function(x, cfg) {
  f <- .ampliseq_files(x, cfg, "kraken2/ASV_tax.*.kraken2.tsv")
  tax <- .read_tsv(f$taxf, "ASV_ID", "Kraken2 taxonomy")
  .attach_decontaminated(.ampliseq_kraken2_table(f$asv, tax, f$taxf), x, f,
                         function(a) .ampliseq_kraken2_table(a, tax, f$taxf))
}

# ---- EPI2ME wf-16s -----------------------------------------------------------------------------------
adapt_wf16s <- function(x, cfg) {
  p <- cs_path(cfg, x$path)
  if (dir.exists(p)) p <- file.path(p, "Reports", "abundance_table_species.tsv")
  df <- .read_tsv(p, "tax", "wf-16s abundance table")
  samples <- setdiff(names(df), c("tax", "total"))
  li <- .split_lineage(df$tax, c("domain", "kingdom", "phylum", "class", "order", "family", "genus", "species"))
  li$kingdom <- NULL
  li[grepl("^Unclassified", df$tax), ] <- NA                         # counted as unassigned
  m <- as.matrix(df[, samples, drop = FALSE])
  rownames(m) <- df$tax
  cs_collapse(cs_table(m, li))
}
