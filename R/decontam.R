.spearman <- function(m, conc) {
  ok <- !is.na(conc)
  if (sum(ok) < 3) return(rep(NA_real_, nrow(m)))
  apply(m[, ok, drop = FALSE], 1, function(v) suppressWarnings(stats::cor(v, conc[ok], method = "spearman")))
}

cs_decontam <- function(project, thresholds = c(0.01, 0.1, 0.5)) {
  s <- project$samples; fold <- project$config$enrichment_fold
  th_rows <- list(); sc_rows <- list(); cl_rows <- list()
  for (id in names(project$filtered)) {
    fo <- project$filtered[[id]]
    libs <- c(fo$tissue, fo$controls)
    is_c <- libs %in% fo$controls
    conc <- s$dna_conc[match(libs, s$sample_code)]
    g <- cs_rank(fo$raw, "genus", libs)
    share <- rowSums(g[, fo$tissue, drop = FALSE]) / max(sum(g[, fo$tissue]), 1)
    can_comb <- sum(!is.na(conc[!is_c])) >= 3
    prev <- cs_decontam_flags(g, is_c, method = "prevalence")
    comb <- if (can_comb) cs_decontam_flags(g, is_c, conc, method = "combined") else NULL
    for (me in c("prevalence", if (can_comb) "combined")) {
      fl <- if (me == "prevalence") prev else comb
      for (th in thresholds) {
        hit <- fl$taxon[!is.na(fl$p) & fl$p < th]
        th_rows[[length(th_rows) + 1]] <- data.frame(classification = id, method = me, threshold = th,
          flagged = length(hit), tissue_read_pct = 100 * sum(share[hit]))
      }
    }
    rel_t <- cs_rel(g[, fo$tissue, drop = FALSE])
    sc_rows[[id]] <- data.frame(classification = id, genus = prev$taxon, p_prevalence = prev$p_prevalence,
      p_frequency = if (can_comb) comb$p_frequency else NA_real_,
      p_combined = if (can_comb) comb$p else NA_real_,
      rho_dna_conc_raw = .spearman(rel_t[prev$taxon, , drop = FALSE], conc[!is_c]))
    a <- fo$analysis_libs
    gt <- cs_rel(cs_rank(fo$filt, "genus", a))
    tm <- rowMeans(gt)
    gc <- cs_rel(cs_rank(fo$raw, "genus", fo$controls))
    cm <- rowMeans(gc)
    gen <- rownames(gt)
    cmv <- ifelse(gen %in% names(cm), cm[gen], 0)
    cl_rows[[id]] <- data.frame(classification = id, genus = gen, tissue_mean_pct = 100 * unname(tm),
      control_mean_pct = 100 * unname(cmv),
      in_controls = ifelse(gen %in% rownames(gc), rowSums(gc > 0)[gen], 0),
      ratio = ifelse(cmv > 0, unname(tm) / cmv, Inf),
      class = ifelse(cmv == 0 | tm >= fold * cmv, "tissue-enriched", ifelse(tm >= cmv, "shared", "control-dominant")),
      rho_dna_conc = .spearman(gt, s$dna_conc[match(a, s$sample_code)]), stringsAsFactors = FALSE)
  }
  project$decontam <- list(thresholds = do.call(rbind, th_rows), scores = do.call(rbind, sc_rows),
                           classes = do.call(rbind, cl_rows))
  rownames(project$decontam$scores) <- rownames(project$decontam$classes) <- NULL
  project
}
