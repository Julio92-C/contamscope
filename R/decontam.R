.spearman <- function(m, conc) {
  ok <- !is.na(conc)
  if (sum(ok) < 3) return(rep(NA_real_, nrow(m)))
  apply(m[, ok, drop = FALSE], 1, function(v) suppressWarnings(stats::cor(v, conc[ok], method = "spearman")))
}

#' Assess the negative controls
#'
#' Scores exactly what the filter scored (its input table, libraries and levels). Classifies each genus by its mean
#' abundance in samples versus controls as `"sample-enriched"`, `"shared"` or `"control-dominant"`, and tabulates
#' how many taxa, and what share of sample reads, each decontam threshold would flag, for each method and unit.
#' The control mean is over the controls that have reads assigned to a genus: an empty control has no composition.
#'
#' @param project A `cs_project` after [cs_filter()].
#' @param thresholds decontam thresholds to tabulate (the configured threshold is always added).
#' @return `project` with `project$decontam`, a list of three data frames: `thresholds` (flagged taxa and sample
#'   read percentage per classification, method, unit, level and threshold), `scores` (decontam p-values, prevalence
#'   counts and the Spearman correlation with DNA concentration, per taxon) and `classes` (the genus classes).
#' @export
cs_decontam <- function(project, thresholds = c(0.01, 0.1, 0.5)) {
  .need(project, "filtered", "cs_decontam", "cs_filter")
  s <- project$samples; fold <- project$config$enrichment_fold
  th_rows <- list(); sc_rows <- list(); cl_rows <- list()
  for (id in names(project$filtered)) {
    fo <- project$filtered[[id]]
    .need_libs(fo, id, "cs_decontam")
    # score exactly what the filter scored: its input table, libraries and levels, with the method it applied
    # (plus prevalence for comparison; with precomputed or none, combined is added when the data allow it)
    inp <- fo$decontam_input
    is_c <- inp$is_control; conc <- inp$conc
    methods <- if (fo$method %in% c("prevalence", "combined")) unique(c("prevalence", fo$method))
               else c("prevalence", if (.can_combine(conc, is_c)) "combined")
    fl <- lapply(stats::setNames(methods, methods), function(me) .decontam_score(inp, me))
    prev <- fl$prevalence; comb <- fl$combined
    for (lv in unique(prev$level)) {
      rk <- cs_rank(inp$table, lv, inp$libs)
      tis <- intersect(fo$sample_libs, colnames(rk))
      share <- rowSums(rk[, tis, drop = FALSE]) / max(sum(rk[, tis]), 1)
      # every method at every threshold, counted both ways: one column per library, one per patient.
      # The gap between the two units is the pseudoreplication, so both rows are always written.
      for (me in methods) {
        f_ <- fl[[me]][fl[[me]]$level == lv, , drop = FALSE]
        for (un in .DECONTAM_UNITS) {
          pv <- if (un == "patient") f_$p_patient else f_$p
          if (is.null(pv) || all(is.na(pv))) next
          for (th in sort(unique(c(thresholds, inp$threshold)))) {
            hit <- f_$taxon[!is.na(pv) & pv < th]
            th_rows[[length(th_rows) + 1]] <- data.frame(classification = id, method = me, unit = un,
              level = lv, threshold = th, flagged = length(hit),
              sample_read_pct = 100 * sum(share[hit]), stringsAsFactors = FALSE)
          }
        }
      }
      pl <- prev[prev$level == lv, , drop = FALSE]
      cb <- if (is.null(comb)) NULL else comb[comb$level == lv, , drop = FALSE]
      rel_t <- cs_rel(rk[, !is_c, drop = FALSE])
      sc_rows[[length(sc_rows) + 1]] <- data.frame(classification = id, level = lv, taxon = pl$taxon,
        p_prevalence = pl$p_prevalence, p_prevalence_patient = pl$p_prevalence_patient,
        p_frequency = if (is.null(cb)) NA_real_ else cb$p_frequency[match(pl$taxon, cb$taxon)],
        p_combined = if (is.null(cb)) NA_real_ else cb$p[match(pl$taxon, cb$taxon)],
        p_combined_patient = if (is.null(cb)) NA_real_ else cb$p_patient[match(pl$taxon, cb$taxon)],
        prev_sample = pl$prev_sample, prev_sample_patients = pl$prev_sample_patients,
        prev_control = pl$prev_control, prev_control_patients = pl$prev_control_patients,
        rho_dna_conc_raw = .spearman(rel_t[pl$taxon, , drop = FALSE], conc[!is_c]), stringsAsFactors = FALSE)
    }
    a <- fo$analysis_libs
    gt <- cs_rel(cs_rank(fo$filt, "genus", a))
    # the sample mean averages over patients, as every other composition mean in the run does, so the
    # class table and the composition tables weigh the cohort the same way. The control mean stays
    # per control, because a control has no patient, and so does rho, because the DNA concentration
    # it correlates against is a property of the library.
    tm <- rowMeans(.by_patient(gt, a, s$patient[match(a, s$sample_code)]))
    gc <- cs_rank(fo$raw, "genus", fo$controls)
    cm <- .control_mean(gc)
    gen <- rownames(gt)
    cmv <- ifelse(gen %in% names(cm), cm[gen], 0)
    cl_rows[[id]] <- data.frame(classification = id, genus = gen, sample_mean_pct = 100 * unname(tm),
      control_mean_pct = 100 * unname(cmv),
      in_controls = ifelse(gen %in% rownames(gc), rowSums(gc > 0)[gen], 0),
      ratio = ifelse(cmv > 0, unname(tm) / cmv, Inf),
      class = ifelse(cmv == 0 | tm >= fold * cmv, "sample-enriched", ifelse(tm >= cmv, "shared", "control-dominant")),
      rho_dna_conc = .spearman(gt, s$dna_conc[match(a, s$sample_code)]), stringsAsFactors = FALSE)
  }
  bind <- function(x) { if (!length(x)) return(NULL); y <- do.call(rbind, x); rownames(y) <- NULL; y }
  project$decontam <- list(thresholds = bind(th_rows), scores = bind(sc_rows), classes = bind(cl_rows))
  project
}
