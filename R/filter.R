# decontam's combined method needs a positive DNA concentration for at least 3 non-control libraries
.can_combine <- function(conc, is_control) sum(!is_control & !is.na(conc) & conc > 0) >= 3

# decontam on a taxa x libraries matrix. Prevalence uses every library; frequency uses the sample
# libraries with a DNA concentration; "combined" joins the two p-values with Fisher's method.
# decontam::isContaminant subsets the table with seqtab[batch == bat, ] (no drop = FALSE), so a table with a
# single taxon collapses to a vector and apply() fails. An all-zero padding column keeps the table 2-D without
# changing library totals (frequency) or any other taxon's presence (prevalence); its row is dropped.
.is_contaminant <- function(counts, ...) {
  if (nrow(counts) == 0) return(numeric(0))
  lib_by_taxon <- t(counts)
  if (ncol(lib_by_taxon) == 1) lib_by_taxon <- cbind(lib_by_taxon, pad = 0)
  decontam::isContaminant(lib_by_taxon, ...)$p[seq_len(nrow(counts))]
}

cs_decontam_flags <- function(mat, is_control, conc = NULL, method = c("prevalence", "combined"), threshold = 0.1) {
  method <- match.arg(method)
  keep <- rowSums(mat) > 0
  mat <- mat[keep, , drop = FALSE]
  p_prev <- suppressWarnings(.is_contaminant(mat, neg = is_control, method = "prevalence",
                                                  threshold = threshold))
  p_freq <- rep(NA_real_, nrow(mat))
  if (method == "combined") {
    if (!.can_combine(conc, is_control)) stop("cs_decontam_flags: the combined method needs a DNA concentration for at least 3 sample libraries")
    use <- !is_control & !is.na(conc) & conc > 0
    sub <- mat[, use, drop = FALSE]
    ok <- rowSums(sub) > 0
    if (any(ok)) p_freq[ok] <- suppressWarnings(.is_contaminant(sub[ok, , drop = FALSE], conc = conc[use],
                                                                    method = "frequency", threshold = threshold))
  }
  p <- ifelse(is.na(p_freq), p_prev, ifelse(is.na(p_prev), p_freq,
              stats::pchisq(-2 * log(p_prev * p_freq), df = 4, lower.tail = FALSE)))
  data.frame(taxon = rownames(mat), p_prevalence = p_prev, p_frequency = p_freq, p = p,
             contaminant = !is.na(p) & p < threshold,
             prev_control = rowSums(mat[, is_control, drop = FALSE] > 0),
             prev_sample = rowSums(mat[, !is_control, drop = FALSE] > 0), stringsAsFactors = FALSE)
}

# Scores every configured level of a decontam input (the table and libraries the filter scores) with one method
.decontam_score <- function(inp, method) {
  out <- list()
  for (lv in inp$levels) {
    rk <- cs_rank(inp$table, lv, inp$libs)
    if (nrow(rk) == 0) next
    fl <- cs_decontam_flags(rk, inp$is_control, inp$conc, method, inp$threshold)
    fl$level <- lv
    out[[lv]] <- fl
  }
  if (!length(out)) return(NULL)
  fl <- do.call(rbind, out)
  rownames(fl) <- NULL
  fl
}

.sample_reads <- function(tab, sample_libs) sum(tab$counts[, intersect(sample_libs, colnames(tab$counts)), drop = FALSE])

.filter_one <- function(tab, s, cfg) {
  id <- cs_meta(tab, "id"); f <- cfg$filter; dc <- .decontam_cfg(cfg, id)
  libs <- colnames(tab$counts)
  m <- s[match(libs, s$sample_code), ]
  sample_libs <- libs[!is.na(m$group)]; ctrl <- libs[m$is_control]
  prok <- function(t) cs_rows(t, t$lineage$domain %in% c("Bacteria", "Archaea"))
  min_taxon <- function(t) { t$counts[t$counts < f$min_reads_taxon] <- 0; cs_rows(t, rowSums(t$counts) > 0) }
  rm_genera <- function(t) cs_rows(t, !(t$lineage$genus %in% unlist(f$remove_genera)))
  dlibs <- if (identical(dc$libraries, "all")) libs else c(sample_libs, ctrl)
  is_c <- s$is_control[match(dlibs, s$sample_code)]
  conc <- s$dna_conc[match(dlibs, s$sample_code)]
  method <- dc$method
  if (method == "auto") method <- if (.can_combine(conc, is_c)) "combined" else "prevalence"
  flags <- NULL; removed <- character(0)
  # what decontam scores: the table after the read minimum and removed genera, on the decontam libraries
  inp <- list(table = rm_genera(min_taxon(prok(tab))), libs = dlibs, is_control = is_c, conc = conc,
              levels = dc$levels, threshold = dc$threshold)
  if (method == "precomputed") {
    dec <- attr(tab, "decontaminated")
    if (is.null(dec)) stop(id, ": decontam method 'precomputed' needs a decontaminated table (adapter option decontaminated: true)", call. = FALSE)
    a <- prok(dec); b <- min_taxon(a); filt <- rm_genera(b)
    steps <- c(`decontam (precomputed)` = .sample_reads(tab, sample_libs) - .sample_reads(dec, sample_libs),
               .nonbacterial_steps(dec, a, sample_libs, isTRUE(attr(tab, "shotgun"))),
               `taxon below read minimum` = .sample_reads(a, sample_libs) - .sample_reads(b, sample_libs),
               `removed genera` = .sample_reads(b, sample_libs) - .sample_reads(filt, sample_libs))
  } else {
    a <- prok(tab); b <- min_taxon(a); c2 <- inp$table; filt <- c2
    if (method %in% c("prevalence", "combined")) {
      if (!any(is_c, na.rm = TRUE)) stop(id, ": no negative control libraries in this output - decontam cannot run", call. = FALSE)
      flags <- .decontam_score(inp, method)
      hit <- if (is.null(flags)) flags else flags[flags$contaminant, , drop = FALSE]
      gflag <- as.character(hit$taxon[hit$level == "genus"]); sflag <- as.character(hit$taxon[hit$level != "genus"])
      sflag <- setdiff(sflag, c2$lineage$species[c2$lineage$genus %in% gflag])
      filt <- cs_rows(c2, !(c2$lineage$genus %in% gflag | c2$lineage$species %in% sflag))
      removed <- c(gflag, sflag)
    }
    steps <- c(.nonbacterial_steps(tab, a, sample_libs, isTRUE(attr(tab, "shotgun"))),
               `taxon below read minimum` = .sample_reads(a, sample_libs) - .sample_reads(b, sample_libs),
               `removed genera` = .sample_reads(b, sample_libs) - .sample_reads(c2, sample_libs),
               decontam = .sample_reads(c2, sample_libs) - .sample_reads(filt, sample_libs))
  }
  total <- .sample_reads(tab, sample_libs)
  depth <- stats::setNames(numeric(length(sample_libs)), sample_libs)
  have <- intersect(sample_libs, colnames(filt$counts))
  depth[have] <- colSums(filt$counts[, have, drop = FALSE])
  analysis_libs <- sample_libs[depth >= f$min_lib_reads]
  steps <- c(steps, `libraries below depth` = .sample_reads(filt, setdiff(sample_libs, analysis_libs)),
             retained = .sample_reads(filt, analysis_libs))
  list(raw_all = tab, raw = prok(tab), filt = filt, method = method,
       steps = data.frame(step = names(steps), reads = unname(steps), pct = 100 * unname(steps) / max(total, 1),
                          stringsAsFactors = FALSE),
       flags = flags, removed = removed, decontam_input = inp, sample_libs = sample_libs, controls = ctrl,
       analysis_libs = analysis_libs)
}

# Reads that are not Bacteria/Archaea: one step for amplicon tables; for shotgun tables split into
# unclassified (no domain), host (phylum Chordata) and other non-bacterial
.nonbacterial_steps <- function(t, prok, sample_libs, shotgun) {
  all <- .sample_reads(t, sample_libs) - .sample_reads(prok, sample_libs)
  if (!shotgun) return(c(`non-bacterial / unassigned` = all))
  li <- t$lineage
  un <- .sample_reads(cs_rows(t, li$domain %in% "unassigned"), sample_libs)
  host <- .sample_reads(cs_rows(t, !li$domain %in% c("Bacteria", "Archaea", "unassigned") & li$phylum %in% "Chordata"), sample_libs)
  c(unclassified = un, host = host, `other non-bacterial` = all - un - host)
}

cs_filter <- function(project) {
  project$filtered <- lapply(project$tables, .filter_one, s = project$samples, cfg = project$config)
  project
}
