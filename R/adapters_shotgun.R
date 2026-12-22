# Shotgun profiler adapters (spec 2026-10-14-shotgun-adapters-design.md)

# Marks a shotgun table; relative abundances are kept as parts per million
.shotgun <- function(tab, units = "reads", notes = character(0)) {
  attr(tab, "shotgun") <- TRUE
  attr(tab, "units") <- units
  attr(tab, "adapter_notes") <- notes
  tab
}

# Files of a per-sample output: `path` is a folder (searched with `pattern`) or a glob
.sample_files <- function(x, cfg, default_pattern) {
  p <- cs_path(cfg, x$path)
  files <- if (dir.exists(p)) Sys.glob(file.path(p, x$pattern %||% default_pattern)) else Sys.glob(p)
  files <- files[!dir.exists(files)]
  if (!length(files)) stop(x$adapter, ": no files match ", if (dir.exists(p)) file.path(p, x$pattern %||% default_pattern) else p)
  code <- .sample_codes(basename(files), x$sample_regex %||% "^([^.]+)", x$adapter)
  if (anyDuplicated(code)) stop(x$adapter, ": two files give library ", code[duplicated(code)][1], " (adjust sample_regex)")
  stats::setNames(files, code)
}

# Library code = the first group of `rx` in each name
.sample_codes <- function(names, rx, adapter) {
  hit <- regmatches(names, regexec(rx, names, perl = TRUE))
  bad <- vapply(hit, length, 0L) < 2
  if (any(bad)) stop(adapter, ": sample_regex '", rx, "' does not match (with a group) ", names[bad][1])
  vapply(hit, `[`, "", 2)
}

# ---- Kraken2 / Bracken reports ---------------------------------------------------------------------
# A report: 6 columns (pct, clade, direct, rank, taxid, name) or 8 with --report-minimizer-data
.read_kreport <- function(path) {
  if (file.info(path)$size == 0) stop("Kraken2 report is empty: ", path)
  x <- utils::read.delim(path, header = FALSE, quote = "", stringsAsFactors = FALSE, comment.char = "",
                         strip.white = FALSE, colClasses = "character")
  if (ncol(x) == 8) x <- x[, c(1:3, 6:8)]
  if (ncol(x) != 6) stop("not a Kraken2 report (", ncol(x), " columns): ", path)
  names(x) <- c("pct", "clade", "direct", "rank", "taxid", "name")
  x$direct <- as.numeric(x$direct)
  x
}

#' Lineage of every taxon in a Kraken2 report
#'
#' Builds the seven ranks (D, P, C, O, F, G, S) of each line from the report's indentation. Needed for custom
#' databases, for which ampliseq leaves the rank columns empty. Only lines with exactly these rank codes fill a
#' column (sub-ranks such as `S1` do not); a rank the line does not have is `NA`. The exception is the domain: when
#' it is missing under an NCBI "acellular root" (rank `R`), the top-level name (for example `Viruses`) fills `D`.
#'
#' @param report Path to a Kraken2 or Bracken report, or the report already read as a data frame (with the
#'   columns `pct`, `clade`, `direct`, `rank`, `taxid` and `name`).
#' @return A character matrix with one row per report line (row names are the taxonomy ids) and columns `D`, `P`,
#'   `C`, `O`, `F`, `G`, `S`.
#' @export
#' @examples
#' f <- system.file("extdata", "shotgun", "kraken2", "S1.kraken2.report.txt", package = "contamscope")
#' head(kraken2_report_lineage(f))
kraken2_report_lineage <- function(report) {
  x <- if (is.data.frame(report)) report else .read_kreport(report)
  depth <- nchar(sub("\\S.*$", "", x$name)) %/% 2
  name <- trimws(x$name)
  codes <- c("D", "P", "C", "O", "F", "G", "S")
  out <- matrix(NA_character_, nrow(x), 7, dimnames = list(as.character(x$taxid), codes))
  stack_name <- character(0); stack_rank <- character(0)
  for (i in seq_len(nrow(x))) {
    keep <- seq_len(min(depth[i], length(stack_name)))
    stack_name <- c(stack_name[keep], name[i]); stack_rank <- c(stack_rank[keep], x$rank[i])
    for (k in seq_along(stack_rank)) if (stack_rank[k] %in% codes) out[i, stack_rank[k]] <- stack_name[k]
    # 2025 NCBI taxonomy: Viruses is an "acellular root" (rank R1), not a D; use the top-level name
    if (is.na(out[i, "D"]) && length(stack_name) >= 2 && stack_rank[1] == "R" && stack_name[2] != "cellular organisms")
      out[i, "D"] <- stack_name[2]
  }
  out
}

adapt_kraken2 <- function(x, cfg) {
  files <- .sample_files(x, cfg, "*report*")
  per <- lapply(files, function(f) {
    r <- .read_kreport(f)
    r <- r[suppressWarnings(as.numeric(r$clade)) > 0, , drop = FALSE]     # --report-zero-counts rows
    li <- kraken2_report_lineage(r)
    keep <- r$direct > 0
    list(n = stats::setNames(r$direct[keep], r$taxid[keep]), li = li[keep, , drop = FALSE], u = any(r$rank == "U"))
  })
  noU <- names(per)[!vapply(per, `[[`, TRUE, "u")]
  ids <- unique(unlist(lapply(per, function(p) names(p$n))))
  m <- matrix(0, length(ids), length(per), dimnames = list(ids, names(per)))
  li <- matrix(NA_character_, length(ids), 7, dimnames = list(ids, NULL))
  seen <- character(0)
  for (s in names(per)) {
    m[names(per[[s]]$n), s] <- per[[s]]$n
    new <- setdiff(rownames(per[[s]]$li), seen)                    # lineage from the first report with the taxid
    li[new, ] <- per[[s]]$li[new, , drop = FALSE]
    seen <- c(seen, new)
  }
  li <- as.data.frame(li, stringsAsFactors = FALSE); names(li) <- CS_RANKS
  .shotgun(cs_collapse(cs_table(m, li)), notes = if (length(noU))
    sprintf("no unclassified row in the report of %s (Bracken output?): shares there are of the reads Bracken kept",
            paste(noU, collapse = ", ")))
}

# ---- nf-core/taxprofiler: taxpasta merged table ----------------------------------------------------------
.TAXPASTA_META <- c("taxonomy_id", "name", "rank", "lineage", "rank_lineage", "id_lineage", "rank_id_lineage")

# Profilers whose taxpasta rows are reads assigned directly to each taxon (they add up), and those whose
# rows are cumulative abundances at every rank (only species rows are kept, as relative abundances)
.TAXPASTA_DIRECT <- c("kraken2", "bracken", "krakenuniq", "centrifuge", "kaiju")
.TAXPASTA_CUMULATIVE <- c("metaphlan", "motus")

adapt_taxpasta <- function(x, cfg) {
  prof <- tolower(x$profiler %||% "")
  if (!prof %in% c(.TAXPASTA_DIRECT, .TAXPASTA_CUMULATIVE))
    stop("taxpasta: set 'profiler:' to the profiler that made the table (one of ",
         paste(c(.TAXPASTA_DIRECT, .TAXPASTA_CUMULATIVE), collapse = ", "), ")")
  df <- .read_tsv(cs_path(cfg, x$path), c("taxonomy_id", "lineage", "rank_lineage"), "taxpasta table", na = c("NA", ""))
  samples <- setdiff(names(df), .TAXPASTA_META)
  notes <- character(0)
  if (prof %in% .TAXPASTA_CUMULATIVE) {
    if (!"rank" %in% names(df)) stop("taxpasta: a ", prof, " table needs the 'rank' column (taxpasta --add-rank)")
    df <- df[df$rank %in% "species", , drop = FALSE]
    notes <- sprintf("%s rows are cumulative per rank: species rows only, as relative abundances", prof)
  }
  map <- c(superkingdom = "domain", domain = "domain", `acellular root` = "domain", phylum = "phylum",
           class = "class", order = "order", family = "family", genus = "genus", species = "species")
  li <- t(vapply(seq_len(nrow(df)), function(i) {
    nm <- strsplit(as.character(df$lineage[i] %||% ""), ";", fixed = TRUE)[[1]]
    rk <- strsplit(as.character(df$rank_lineage[i] %||% ""), ";", fixed = TRUE)[[1]]
    out <- stats::setNames(rep(NA_character_, 7), CS_RANKS)
    if (length(nm) && length(nm) == length(rk)) {
      ok <- trimws(rk) %in% names(map)
      out[map[trimws(rk[ok])]] <- trimws(nm[ok])
    }
    out
  }, character(7)))
  nm_n <- lengths(strsplit(ifelse(is.na(df$lineage), "", df$lineage), ";", fixed = TRUE))
  rk_n <- lengths(strsplit(ifelse(is.na(df$rank_lineage), "", df$rank_lineage), ";", fixed = TRUE))
  if (any(nm_n != rk_n)) notes <- c(notes, sprintf("%d rows whose lineage and rank_lineage differ in length were read as unclassified", sum(nm_n != rk_n)))
  m <- as.matrix(df[, samples, drop = FALSE])
  m[is.na(m)] <- 0
  rownames(m) <- as.character(df$taxonomy_id)
  if (!is.null(x$sample_regex)) colnames(m) <- .sample_codes(colnames(m), x$sample_regex, "taxpasta")
  units <- "reads"
  if (prof %in% .TAXPASTA_CUMULATIVE) {
    m <- sweep(m, 2, pmax(colSums(m), .Machine$double.eps), "/") * 1e6       # parts per million of the species
    units <- "relative"
  }
  .shotgun(cs_collapse(cs_table(m, as.data.frame(li, stringsAsFactors = FALSE))), units, notes)
}

# ---- MetaPhlAn ----------------------------------------------------------------------------------------------
# "k__Bacteria|p__X|...|s__Genus_species" -> one lineage row; only species rows are kept
.mpa_lineage <- function(clade) {
  pre <- c(k = "domain", d = "domain", p = "phylum", c = "class", o = "order", f = "family", g = "genus", s = "species")
  out <- t(vapply(strsplit(clade, "|", fixed = TRUE), function(p) {
    o <- stats::setNames(rep(NA_character_, 7), CS_RANKS)
    k <- sub("__.*$", "", p); v <- gsub("_", " ", sub("^[a-z]__", "", p))
    ok <- k %in% names(pre)
    o[pre[k[ok]]] <- v[ok]
    o
  }, character(7)))
  as.data.frame(out, stringsAsFactors = FALSE)
}

.mpa_keep <- function(clade) {
  last <- sub("^.*\\|", "", clade)
  startsWith(last, "s__") | toupper(clade) %in% c("UNCLASSIFIED", "UNKNOWN")
}

# Reads a MetaPhlAn file: comment lines start with '#'; the header is the line holding 'clade_name' (or 'ID')
.read_mpa <- function(path) {
  if (!file.exists(path)) stop("MetaPhlAn file not found: ", path)
  lines <- readLines(path, warn = FALSE)
  h <- which(grepl("^#?\\s*(clade_name|ID)\\t", lines))[1]
  if (is.na(h)) stop("MetaPhlAn file has no 'clade_name' header: ", path)
  body <- lines[-seq_len(h)]
  body <- body[nzchar(body) & !startsWith(body, "#")]
  df <- utils::read.delim(text = c(sub("^#\\s*", "", lines[h]), body), check.names = FALSE, quote = "",
                          stringsAsFactors = FALSE, na.strings = c("NA", "-"))
  names(df)[1] <- "clade_name"
  df
}

adapt_metaphlan <- function(x, cfg) {
  p <- cs_path(cfg, x$path)
  if (dir.exists(p)) {
    files <- .sample_files(x, cfg, "*profile*")
    per <- lapply(files, .read_mpa)
    has <- vapply(per, function(d) "estimated_number_of_reads_from_the_clade" %in% names(d), TRUE)
    reads <- all(has)
    notes <- if (any(has) && !reads) sprintf("profiles without read statistics (%s): every profile read as relative abundance",
                                             paste(names(per)[!has], collapse = ", ")) else character(0)
    col <- if (reads) "estimated_number_of_reads_from_the_clade" else "relative_abundance"
    if (!all(vapply(per, function(d) col %in% names(d), TRUE))) stop("metaphlan: profiles lack '", col, "'")
    clades <- unique(unlist(lapply(per, function(d) d$clade_name[.mpa_keep(d$clade_name)])))
    m <- matrix(0, length(clades), length(per), dimnames = list(clades, names(per)))
    for (s in names(per)) {
      d <- per[[s]][.mpa_keep(per[[s]]$clade_name), ]
      m[d$clade_name, s] <- as.numeric(d[[col]])
    }
  } else {
    d <- .read_mpa(p)
    samples <- setdiff(names(d), c("clade_name", "NCBI_tax_id", "clade_taxid"))
    if (!is.null(x$sample_regex)) {
      new <- .sample_codes(samples, x$sample_regex, "metaphlan")
      names(d)[match(samples, names(d))] <- new; samples <- new
    }
    d <- d[.mpa_keep(d$clade_name), , drop = FALSE]
    m <- as.matrix(d[, samples, drop = FALSE]); rownames(m) <- d$clade_name
    reads <- FALSE; notes <- character(0)
  }
  m[is.na(m)] <- 0
  if (!reads) m <- m * 1e4                                         # % -> parts per million
  li <- .mpa_lineage(rownames(m))
  li[toupper(rownames(m)) %in% c("UNCLASSIFIED", "UNKNOWN"), ] <- NA
  .shotgun(cs_collapse(cs_table(m, li)), if (reads) "reads" else "relative", notes)
}
