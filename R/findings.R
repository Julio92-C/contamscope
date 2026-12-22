.f <- function(id, value, source, unit = "", classification = NA_character_, group = NA_character_)
  list(id = id, value = value, unit = unit, classification = classification, group = group, source = source, verified = NA)

#' Findings as tokens
#'
#' Every number a report may quote, as a list of findings. Each finding has an `id`, a `value`, a `unit`, the
#' `classification` and `group` it belongs to (`NA` when it does not), the `source` table it comes from and a
#' `verified` flag (`NA` until [cs_verify()] has run). Covers library, genus and read counts per group, the leading
#' and beneath-control genera, the core, group intersections, resampling, comparison sets, the robustness and
#' confounding results and the settings used. [cs_write()] saves the list as `findings.json`.
#'
#' @param project A `cs_project` after [cs_confound()].
#' @return A list of findings.
#' @export
cs_findings <- function(project) {
  out <- list()
  add <- function(...) out[[length(out) + 1]] <<- .f(...)
  step_unit <- .fill_labels("% of {sample} reads", .cs_labels(project$config))
  smp <- project$samples
  n_input <- table(as.character(smp$group[!smp$is_control]))
  add("controls", sum(smp$is_control), "standard/samples.tsv", "libraries")
  # How unevenly the libraries sit across the patients. A report that computes per patient has to be
  # able to quote the imbalance that makes it necessary, rather than typing it in.
  lpp <- table(as.character(stats::na.omit(smp$patient[!smp$is_control])))
  if (length(lpp)) {
    add("libraries_per_patient|max", max(lpp), "standard/samples.tsv", "libraries")
    add("libraries_per_patient|median", stats::median(as.integer(lpp)), "standard/samples.tsv", "libraries")
    add("libraries_per_patient|patients_with_one", sum(lpp == 1), "standard/samples.tsv", "patients")
    add("libraries_per_patient|patients", length(lpp), "standard/samples.tsv", "patients")
  }
  for (id in names(project$summary)) {
    smi <- project$summary[[id]]
    for (i in seq_len(nrow(smi$groups))) {
      r <- smi$groups[i, ]; g <- r$group
      add(sprintf("%s|%s|libraries", id, g), r$libraries, "groups.csv", "libraries", id, g)
      add(sprintf("%s|%s|genera", id, g), r$genera, "groups.csv", "genera", id, g)
      add(sprintf("%s|%s|median_reads", id, g), r$median_reads, "groups.csv",
          if (identical(attr(project$filtered[[id]]$raw_all, "units"), "relative")) "parts per million" else "reads", id, g)
      if (!is.null(r$patients)) add(sprintf("%s|%s|patients", id, g), r$patients, "groups.csv", "patients", id, g)
      # what the group started with and what the depth filter took: a negligible share of the reads
      # can still be a large share of one group's libraries, and only this pair shows it
      gi <- as.character(g)
      if (!is.na(n_input[gi])) {
        add(sprintf("%s|%s|libraries_input", id, g), as.integer(n_input[gi]), "standard/samples.tsv", "libraries", id, g)
        add(sprintf("%s|%s|libraries_dropped", id, g), as.integer(n_input[gi]) - r$libraries, "standard/samples.tsv", "libraries", id, g)
      }
      tp <- smi$top[smi$top$group == g & smi$top$rank == 1, ]
      if (nrow(tp)) {
        add(sprintf("%s|%s|top_genus", id, g), tp$genus, "top_genera.csv", "genus", id, g)
        add(sprintf("%s|%s|top_genus_pct", id, g), round(100 * tp$mean_rel, 4), "top_genera.csv", "% mean relative abundance", id, g)
      }
      # every rank, so a report can tabulate the leading genera instead of naming only the first
      tg <- smi$top[smi$top$group == g, ]
      for (j in seq_len(nrow(tg))) {
        add(sprintf("%s|%s|top|%s|genus", id, g, tg$rank[j]), tg$genus[j], "top_genera.csv", "genus", id, g)
        add(sprintf("%s|%s|top|%s|pct", id, g, tg$rank[j]), round(100 * tg$mean_rel[j], 4), "top_genera.csv", "% mean relative abundance", id, g)
      }
      bn <- smi$beneath[smi$beneath$group == g, ]
      for (j in seq_len(NROW(bn))) {
        add(sprintf("%s|%s|beneath|%s|genus", id, g, bn$rank[j]), bn$genus[j], "beneath.csv", "genus", id, g)
        add(sprintf("%s|%s|beneath|%s|pct", id, g, bn$rank[j]), round(100 * bn$mean_rel[j], 4), "beneath.csv", "% mean relative abundance", id, g)
        add(sprintf("%s|%s|beneath|%s|control_pct", id, g, bn$rank[j]), round(100 * bn$control_mean[j], 4), "beneath.csv", "% mean relative abundance", id, g)
        add(sprintf("%s|%s|beneath|%s|enriched", id, g, bn$rank[j]), bn$sample_enriched[j], "beneath.csv", "enriched over controls", id, g)
      }
    }
    add(sprintf("%s|core", id), nrow(smi$core), "core.csv", "genera", id)
    # the core ranked by abundance x prevalence: a report that names no core genus has not read it
    cr <- utils::head(smi$core, project$config$top_n)
    for (j in seq_len(NROW(cr))) {
      add(sprintf("%s|core|%d|genus", id, j), cr$genus[j], "core.csv", "genus", id)
      add(sprintf("%s|core|%d|pct", id, j), round(100 * cr$mean_rel[j], 4), "core.csv", "% mean relative abundance", id)
      add(sprintf("%s|core|%d|prevalence", id, j), round(cr$prevalence[j], 4), "core.csv", "share of libraries", id)
    }
    add(sprintf("%s|shared_all_but_last", id), smi$shared_all_but_last, "intersections.csv", "genera", id)
    for (j in seq_len(NROW(smi$intersections)))
      add(sprintf("intersections|%s|%s|genera", id, smi$intersections$groups[j]), smi$intersections$genera[j],
          "intersections.csv", "genera", id)
    # balanced resampling: whether a dominance difference survives equalising the group sizes
    rs <- smi$resampling
    for (j in seq_len(NROW(rs))) {
      k <- sprintf("resampling|%s|%s", id, rs$group[j])
      add(paste0(k, "|n"), rs$n[j], "resampling.csv", "patients drawn", id, rs$group[j])
      if (!is.null(rs$unit)) add(paste0(k, "|unit"), rs$unit[j], "resampling.csv", "resampling unit", id, rs$group[j])
      for (cc in c("top_share", "lo", "hi"))
        add(paste0(k, "|", cc), round(rs[[cc]][j], 4), "resampling.csv", "share of reads", id, rs$group[j])
    }
    cp <- smi$comparisons
    for (j in seq_len(NROW(cp))) {
      k <- sprintf("comparison|%s|%s|%s", id, cp$comparison[j], cp$set[j])
      for (cc in c("libraries", "patients", "genera")) if (!is.null(cp[[cc]])) add(paste0(k, "|", cc), cp[[cc]][j], "comparison_sets.csv", cc, id)
    }
    st <- project$filtered[[id]]$steps
    for (j in seq_len(nrow(st))) add(sprintf("%s|steps|%s|pct", id, st$step[j]), round(st$pct[j], 4),
                                     "filter_steps.csv", step_unit, id)
    # which taxa decontam actually removed, and how many of them carry no prevalence information
    fl <- project$filtered[[id]]$flags
    if (!is.null(fl) && NROW(fl)) for (lv in unique(as.character(fl$level))) {
      lvl <- fl[as.character(fl$level) == lv, , drop = FALSE]
      sel <- lvl[!is.na(lvl$contaminant) & lvl$contaminant, ]
      add(sprintf("flags|%s|%s|flagged", id, lv), NROW(sel), "decontam_flags.csv", lv, id)
      if (!is.null(lvl$unit)) add(sprintf("flags|%s|%s|unit", id, lv), as.character(lvl$unit[1]),
                                  "decontam_flags.csv", "unit the removal follows", id)
      # the same test counted by patient instead of by library: the gap is the pseudoreplication
      for (u in c("library", "patient")) {
        pv <- if (u == "patient") lvl$p_patient else lvl$p
        if (is.null(pv) || all(is.na(pv))) next
        add(sprintf("flags|%s|%s|%s_unit_flagged", id, lv, u),
            sum(!is.na(pv) & pv < .decontam_cfg(project$config, id)$threshold),
            "decontam_flags.csv", paste(lv, "flagged counting one column per", u), id)
      }
      if (NROW(sel)) {
        add(sprintf("flags|%s|%s|taxa", id, lv), paste(sel$taxon, collapse = ", "), "decontam_flags.csv", lv, id)
        if (!is.null(sel$prev_control) && !is.null(sel$prev_sample))
          add(sprintf("flags|%s|%s|singletons", id, lv), sum(sel$prev_control == 1 & sel$prev_sample == 1),
              "decontam_flags.csv", paste(lv, "seen once in one control and one sample"), id)
        if (!is.null(sel$prev_sample_patients) && any(!is.na(sel$prev_sample_patients)))
          add(sprintf("flags|%s|%s|one_patient_only", id, lv), sum(sel$prev_sample_patients == 1, na.rm = TRUE),
              "decontam_flags.csv", paste(lv, "found in only one patient"), id)
      }
    }
  }
  grid <- project$robust$grid
  for (i in seq_len(nrow(grid))) {
    add(sprintf("robust|%s", grid$statement[i]), grid$verdict[i], "robust_grid.csv", "verdict")
    if (grid$type[i] == "subset") for (id in names(project$summary)) {
      bg <- project$summary[[id]]$by_group
      v <- bg$high_load_share[bg$group == grid$group[i] & bg$genus == grid$genus[i]]
      add(sprintf("%s|%s|high_load_share|%s", id, grid$group[i], grid$genus[i]), round(if (length(v)) v else 0, 4),
          "genus_by_group.csv", "share of libraries", id, grid$group[i])
    }
  }
  pp <- project$confound$per_patient
  for (i in seq_len(NROW(pp))) {
    key <- sprintf("per_patient|%s|%s", pp$statement[i], pp$classification[i])
    add(key, pp$holds_per_patient[i], "per_patient.csv", "holds per patient", pp$classification[i], pp$group[i])
    # the patient and batch columns a written finding quotes (shares 0-1); text values only when present
    for (k in c("top_patient_share", "top_batch_signal_share", "top_batch_library_share"))
      if (!is.null(pp[[k]]) && !is.na(pp[[k]][i])) add(paste0(key, "|", k), round(pp[[k]][i], 4), "per_patient.csv", "share", pp$classification[i], pp$group[i])
    for (k in c("top_patient", "top_batch"))
      if (!is.null(pp[[k]]) && !is.na(pp[[k]][i])) add(paste0(key, "|", k), as.character(pp[[k]][i]), "per_patient.csv", k, pp$classification[i], pp$group[i])
  }
  # the within-patient contrast: counts of patients, so a finding can be written as "n of m patients"
  pd <- project$confound$paired
  for (i in seq_len(NROW(pd))) {
    key <- sprintf("paired|%s|%s", pd$statement[i], pd$classification[i])
    for (k in c("patients_paired", "patients_higher", "patients_lower", "patients_tied", "patients_meeting_fold"))
      if (!is.null(pd[[k]])) add(paste0(key, "|", k), pd[[k]][i], "paired.csv", "patients", pd$classification[i], pd$group[i])
    if (!is.na(pd$p_sign[i])) add(paste0(key, "|p_sign"), signif(pd$p_sign[i], 4), "paired.csv", "sign-test p", pd$classification[i], pd$group[i])
    add(paste0(key, "|direction_consistent"), pd$direction_consistent[i], "paired.csv", "more patients higher than lower",
        pd$classification[i], pd$group[i])
  }
  psim <- project$confound$paired_similarity
  for (i in seq_len(NROW(psim))) {
    key <- sprintf("paired_similarity|%s|%s", psim$classification[i], psim$group[i])
    add(paste0(key, "|patients_paired"), psim$patients_paired[i], "paired_similarity.csv", "patients", psim$classification[i], psim$group[i])
    for (k in c("median_within_patient", "median_between_patient"))
      add(paste0(key, "|", k), round(psim[[k]][i], 4), "paired_similarity.csv", "Bray-Curtis dissimilarity",
          psim$classification[i], psim$group[i])
    if (!is.null(psim$patients_closer_to_own))
      add(paste0(key, "|patients_closer_to_own"), psim$patients_closer_to_own[i], "paired_similarity.csv",
          "patients whose own pair is the closer one", psim$classification[i], psim$group[i])
    if (!is.na(psim$p[i])) add(paste0(key, "|p"), signif(psim$p[i], 4), "paired_similarity.csv",
                               "paired Wilcoxon p", psim$classification[i], psim$group[i])
  }
  th <- project$decontam$thresholds
  for (i in seq_len(NROW(th))) {
    # the unit belongs in the id: the same method at the same threshold flags a different number of
    # taxa depending on whether the prevalence test counted libraries or patients
    k <- sprintf("decontam|%s|%s|%s|%s|%s", th$classification[i], th$method[i],
                 th$unit[i] %||% "library", th$level[i], th$threshold[i])
    add(paste0(k, "|flagged"), th$flagged[i], "decontam_thresholds.csv",
        switch(th$level[i], species = "species", asv = "ASVs", "genera"), th$classification[i])
    # the read share the flagged taxa carry: a count alone cannot say whether a threshold is mild or drastic
    if (!is.null(th$sample_read_pct)) add(paste0(k, "|read_pct"), round(th$sample_read_pct[i], 4),
        "decontam_thresholds.csv", step_unit, th$classification[i])
  }
  cl <- project$decontam$classes
  if (!is.null(cl) && NROW(cl)) for (ci in unique(as.character(cl$classification))) {
    sub <- cl[as.character(cl$classification) == ci, ]
    # how many genera fall in each class and how much of the reads they carry; the three classes
    # are a ratio, not a test, so these counts are the honest way to report them
    for (cls in unique(as.character(sub$class))) {
      s2 <- sub[as.character(sub$class) == cls, ]
      add(sprintf("classes|%s|%s|genera", ci, cls), NROW(s2), "decontam_classes.csv", "genera", ci)
      add(sprintf("classes|%s|%s|read_pct", ci, cls), round(sum(s2$sample_mean_pct, na.rm = TRUE), 4),
          "decontam_classes.csv", step_unit, ci)
    }
    # per-genus class, ratio and DNA-concentration correlation, for the genera a report discusses
    keep <- unique(c(project$summary[[ci]]$top$genus, project$summary[[ci]]$beneath$genus,
                     project$robust$grid$genus[!is.na(project$robust$grid$genus)]))
    for (j in which(sub$genus %in% keep)) {
      k <- sprintf("class|%s|%s", ci, sub$genus[j])
      add(paste0(k, "|class"), sub$class[j], "decontam_classes.csv", "class", ci)
      add(paste0(k, "|sample_pct"), round(sub$sample_mean_pct[j], 4), "decontam_classes.csv", "% mean relative abundance", ci)
      add(paste0(k, "|control_pct"), round(sub$control_mean_pct[j], 4), "decontam_classes.csv", "% mean relative abundance", ci)
      if (is.finite(sub$ratio[j])) add(paste0(k, "|ratio"), round(sub$ratio[j], 4), "decontam_classes.csv", "sample mean / control mean", ci)
      if (!is.na(sub$rho_dna_conc[j])) add(paste0(k, "|rho"), round(sub$rho_dna_conc[j], 4), "decontam_classes.csv",
                                           "Spearman rho with DNA concentration", ci)
    }
  }
  # the confounding screen: one variable at a time, so these are a screen and not a model
  vr <- project$confound$variance
  for (i in seq_len(NROW(vr))) {
    k <- sprintf("variance|%s|%s", vr$classification[i], vr$variable[i])
    add(paste0(k, "|r2"), round(vr$r2[i], 4), "variance_explained.csv", "share of genus-composition variance", vr$classification[i])
    add(paste0(k, "|p"), vr$p[i], "variance_explained.csv", "permutation p", vr$classification[i])
    # n counts whatever the screen treated as one observation, which the scheme decides
    add(paste0(k, "|n"), vr$n[i], "variance_explained.csv",
        if (identical(vr$permutation[i], "patient means")) "patients" else "libraries", vr$classification[i])
    # a p from an unstratified permutation means something different from one restricted to patients,
    # so the scheme has to be quotable beside it
    if (!is.null(vr$permutation)) add(paste0(k, "|permutation"), vr$permutation[i], "variance_explained.csv",
                                      "permutation scheme", vr$classification[i])
    if (!is.null(vr$patients)) add(paste0(k, "|patients"), vr$patients[i], "variance_explained.csv",
                                   "patients", vr$classification[i])
    # the exchangeable unit count: under a between design this, not n, is the effective sample size
    if (!is.null(vr$clusters)) add(paste0(k, "|clusters"), vr$clusters[i], "variance_explained.csv",
                                   "clusters", vr$classification[i])
  }
  # run settings, so the report text can quote them as tokens too (source "config": inputs, not results)
  cfg <- project$config
  for (k in c("top_n", "enrichment_fold", "high_load", "fold_change")) if (!is.null(cfg[[k]])) add(sprintf("config|%s", k), cfg[[k]], "config", "setting")
  if (!is.null(cfg$filter$min_reads_taxon)) add("config|min_reads_taxon", cfg$filter$min_reads_taxon, "config", "setting")
  # the depth floor is one number or one per group; a per-group floor gets a token per group so the
  # report cannot quote a single figure that was never applied to every library
  mlr <- unlist(cfg$filter$min_lib_reads)
  if (length(mlr) && is.null(names(mlr))) add("config|min_lib_reads", mlr[[1]], "config", "setting")
  else for (nm in names(mlr)) add(sprintf("config|min_lib_reads|%s", nm), mlr[[nm]], "config", "setting", NA_character_, nm)
  for (k in c("remove_genera", "remove_species")) {
    v <- as.character(unlist(cfg$filter[[k]]))
    add(sprintf("config|%s|n", k), length(v), "config", "taxa")
    if (length(v)) add(sprintf("config|%s", k), paste(v, collapse = ", "), "config", "taxa")
  }
  for (id in names(project$filtered)) {
    add(sprintf("config|decontam|%s|method", id), project$filtered[[id]]$method, "config", "setting", id)
    dcc <- .decontam_cfg(cfg, id)
    if (!is.null(dcc$threshold)) add(sprintf("config|decontam|%s|threshold", id), dcc$threshold, "config", "setting", id)
    if (!is.null(dcc$unit)) add(sprintf("config|decontam|%s|unit", id), dcc$unit, "config", "setting", id)
    add(sprintf("config|decontam|%s|batch", id), isTRUE(dcc$batch), "config", "setting", id)
    if (isTRUE(dcc$batch)) add(sprintf("config|decontam|%s|batch_combine", id), dcc$batch_combine, "config", "setting", id)
  }
  add("config|scrub|enabled", isTRUE(cfg$filter$scrub$enabled), "config", "setting")
  if (isTRUE(cfg$filter$scrub$enabled)) add("config|scrub|batch", isTRUE(cfg$filter$scrub$batch), "config", "setting")
  out
}

.wcsv <- function(x, dir, name) if (!is.null(x)) utils::write.csv(x, file.path(dir, name), row.names = FALSE)
.wtsv <- function(x, path) utils::write.table(x, path, sep = "\t", quote = FALSE, row.names = FALSE, na = "")

#' Write every output table
#'
#' Writes the CSV tables (`filter_steps.csv`, `decontam_flags.csv`, `decontam_thresholds.csv`,
#' `decontam_classes.csv`, `decontam_scores.csv`, `scrub_p.csv`, the summary tables such as `groups.csv` and
#' `top_genera.csv`, `robust_grid.csv`, `agreement.csv`, `cross_platform.csv`, `variance_explained.csv`,
#' `per_patient.csv`, `paired.csv`, `paired_similarity.csv` and `site_gradient.csv`; a table that does not apply is
#' skipped). It also writes the standard-format inputs for the independent check in `standard/` (sample sheet, counts
#' and lineage per classification, removed taxa and `params.json`), `findings.json` and `run_log.txt`.
#'
#' @param project A `cs_project` after [cs_confound()].
#' @param dir Output folder (created if needed).
#' @return `dir`, invisibly.
#' @export
cs_write <- function(project, dir) {
  dir.create(file.path(dir, "standard"), recursive = TRUE, showWarnings = FALSE)
  ids <- names(project$filtered)
  cat_rows <- function(f) { x <- do.call(rbind, lapply(ids, f)); if (!is.null(x)) rownames(x) <- NULL; x }
  .wcsv(cat_rows(function(i) cbind(classification = i, project$filtered[[i]]$steps)), dir, "filter_steps.csv")
  .wcsv(cat_rows(function(i) if (!is.null(project$filtered[[i]]$flags)) cbind(classification = i, project$filtered[[i]]$flags)), dir, "decontam_flags.csv")
  .wcsv(project$decontam$thresholds, dir, "decontam_thresholds.csv")
  .wcsv(project$decontam$classes, dir, "decontam_classes.csv")
  .wcsv(project$decontam$scores, dir, "decontam_scores.csv")
  sp <- lapply(names(project$filtered), function(i) {
    x <- project$filtered[[i]]$scrub
    if (is.null(x) || !nrow(x)) NULL else data.frame(classification = i, x, stringsAsFactors = FALSE)
  })
  sp <- do.call(rbind, sp)
  if (!is.null(sp)) .wcsv(sp, dir, "scrub_p.csv")
  for (k in c("groups", "by_group", "top", "beneath", "core", "intersections", "resampling", "comparisons", "comparison_genus")) {
    name <- c(groups = "groups.csv", by_group = "genus_by_group.csv", top = "top_genera.csv", beneath = "beneath.csv",
              core = "core.csv", intersections = "intersections.csv", resampling = "resampling.csv",
              comparisons = "comparison_sets.csv", comparison_genus = "comparison_genus.csv")[[k]]
    .wcsv(cat_rows(function(i) project$summary[[i]][[k]]), dir, name)
  }
  .wcsv(project$robust$grid, dir, "robust_grid.csv")
  .wcsv(project$robust$agreement, dir, "agreement.csv")
  .wcsv(project$robust$cross, dir, "cross_platform.csv")
  .wcsv(project$confound$variance, dir, "variance_explained.csv")
  .wcsv(project$confound$per_patient, dir, "per_patient.csv")
  .wcsv(project$confound$paired, dir, "paired.csv")
  .wcsv(project$confound$paired_similarity, dir, "paired_similarity.csv")
  .wcsv(project$confound$site, dir, "site_gradient.csv")
  # standard-format inputs for the independent verification
  st <- file.path(dir, "standard")
  smp <- project$samples; smp$group <- as.character(smp$group)
  # the optional columns travel too when present: the independent check needs the cluster the
  # permutations respected, and the report quotes each control's type and concentration
  keep <- c("sample_code", "group", "is_control", "patient", "batch", "dna_conc",
            intersect(c("run", "control_type", project$config$cluster), names(smp)))
  .wtsv(smp[, unique(keep)], file.path(st, "samples.tsv"))
  for (i in ids) {
    fo <- project$filtered[[i]]
    put <- function(tab, stem) {
      .wtsv(data.frame(feature = rownames(tab$counts), tab$counts, check.names = FALSE), file.path(st, paste0(stem, "_counts.tsv")))
      .wtsv(data.frame(feature = rownames(tab$lineage), tab$lineage, check.names = FALSE), file.path(st, paste0(stem, "_lineage.tsv")))
    }
    put(fo$raw_all, i)
    if (fo$method == "precomputed") put(attr(fo$raw_all, "decontaminated"), paste0(i, "_dec"))
    # SCRuB cannot be recomputed independently: the verifier checks it only removed reads, and its accounting
    if (!is.null(fo$pre_scrub)) put(fo$filt, paste0(i, "_scrub"))
    writeLines(fo$removed, file.path(st, paste0(i, "_removed.txt")))
  }
  f <- project$config$filter
  cfg <- project$config
  dec <- lapply(stats::setNames(ids, ids), function(i) {
    d <- .decontam_cfg(cfg, i)
    list(method = project$filtered[[i]]$method, threshold = d$threshold, unit = d$unit,
         batch = isTRUE(d$batch), batch_combine = if (isTRUE(d$batch)) d$batch_combine else NULL,
         levels = I(as.character(d$levels)),
         libraries = if (is.null(d$libraries)) NULL else I(as.character(unlist(d$libraries))))
  })
  jsonlite::write_json(list(groups = I(as.character(unlist(cfg$groups))), min_reads_taxon = f$min_reads_taxon,
    min_lib_reads = if (is.null(names(unlist(f$min_lib_reads)))) unlist(f$min_lib_reads)[[1]] else as.list(unlist(f$min_lib_reads)),
    remove_genera = I(as.character(unlist(f$remove_genera))),
    remove_species = I(as.character(unlist(f$remove_species))), high_load = cfg$high_load,
    top_n = cfg$top_n, enrichment_fold = cfg$enrichment_fold, fold_change = cfg$fold_change, seed = cfg$seed,
    methods = lapply(project$filtered, `[[`, "method"), decontam = dec,
    scrub = lapply(project$filtered, function(fo) !is.null(fo$pre_scrub)),
    shotgun = lapply(project$filtered, function(fo) isTRUE(attr(fo$raw_all, "shotgun")))),
    file.path(st, "params.json"), auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null")
  jsonlite::write_json(cs_findings(project), file.path(dir, "findings.json"), auto_unbox = TRUE, pretty = TRUE,
                       digits = NA, na = "null")
  ver <- tryCatch(as.character(utils::packageVersion("contamscope")), error = function(e) "dev")
  writeLines(c(sprintf("contamscope %s run: %s", ver, format(Sys.time())),
               sprintf("project: %s; config md5: %s", project$config$project, project$config$config_md5),
               sprintf("%s; decontam %s; vegan %s", R.version.string, utils::packageVersion("decontam"), utils::packageVersion("vegan")),
               sprintf("pending: %s", paste(project$pending, collapse = ", ")),
               "notes:", paste("-", c(project$notes, project$confound$notes))), file.path(dir, "run_log.txt"))
  invisible(dir)
}
