.f <- function(id, value, source, unit = "", classification = NA_character_, group = NA_character_)
  list(id = id, value = value, unit = unit, classification = classification, group = group, source = source, verified = NA)

cs_findings <- function(project) {
  out <- list()
  add <- function(...) out[[length(out) + 1]] <<- .f(...)
  step_unit <- .fill_labels("% of {sample} reads", .cs_labels(project$config))
  for (id in names(project$summary)) {
    smi <- project$summary[[id]]
    for (i in seq_len(nrow(smi$groups))) {
      r <- smi$groups[i, ]; g <- r$group
      add(sprintf("%s|%s|libraries", id, g), r$libraries, "groups.csv", "libraries", id, g)
      add(sprintf("%s|%s|genera", id, g), r$genera, "groups.csv", "genera", id, g)
      add(sprintf("%s|%s|median_reads", id, g), r$median_reads, "groups.csv",
          if (identical(attr(project$filtered[[id]]$raw_all, "units"), "relative")) "parts per million" else "reads", id, g)
      tp <- smi$top[smi$top$group == g & smi$top$rank == 1, ]
      if (nrow(tp)) {
        add(sprintf("%s|%s|top_genus", id, g), tp$genus, "top_genera.csv", "genus", id, g)
        add(sprintf("%s|%s|top_genus_pct", id, g), round(100 * tp$mean_rel, 4), "top_genera.csv", "% mean relative abundance", id, g)
      }
    }
    add(sprintf("%s|core", id), nrow(smi$core), "core.csv", "genera", id)
    add(sprintf("%s|shared_all_but_last", id), smi$shared_all_but_last, "intersections.csv", "genera", id)
    st <- project$filtered[[id]]$steps
    for (j in seq_len(nrow(st))) add(sprintf("%s|steps|%s|pct", id, st$step[j]), round(st$pct[j], 4),
                                     "filter_steps.csv", step_unit, id)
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
  th <- project$decontam$thresholds
  for (i in seq_len(NROW(th))) add(sprintf("decontam|%s|%s|%s|%s|flagged", th$classification[i], th$method[i], th$level[i], th$threshold[i]),
                                   th$flagged[i], "decontam_thresholds.csv", if (identical(th$level[i], "species")) "species" else "genera", th$classification[i])
  # run settings, so the report text can quote them as tokens too (source "config": inputs, not results)
  cfg <- project$config
  for (k in c("top_n", "enrichment_fold", "high_load", "fold_change")) if (!is.null(cfg[[k]])) add(sprintf("config|%s", k), cfg[[k]], "config", "setting")
  for (k in c("min_reads_taxon", "min_lib_reads")) if (!is.null(cfg$filter[[k]])) add(sprintf("config|%s", k), cfg$filter[[k]], "config", "setting")
  for (id in names(project$filtered)) {
    add(sprintf("config|decontam|%s|method", id), project$filtered[[id]]$method, "config", "setting", id)
    thr <- .decontam_cfg(cfg, id)$threshold
    if (!is.null(thr)) add(sprintf("config|decontam|%s|threshold", id), thr, "config", "setting", id)
  }
  out
}

.wcsv <- function(x, dir, name) if (!is.null(x)) utils::write.csv(x, file.path(dir, name), row.names = FALSE)
.wtsv <- function(x, path) utils::write.table(x, path, sep = "\t", quote = FALSE, row.names = FALSE, na = "")

cs_write <- function(project, dir) {
  dir.create(file.path(dir, "standard"), recursive = TRUE, showWarnings = FALSE)
  ids <- names(project$filtered)
  cat_rows <- function(f) { x <- do.call(rbind, lapply(ids, f)); if (!is.null(x)) rownames(x) <- NULL; x }
  .wcsv(cat_rows(function(i) cbind(classification = i, project$filtered[[i]]$steps)), dir, "filter_steps.csv")
  .wcsv(cat_rows(function(i) if (!is.null(project$filtered[[i]]$flags)) cbind(classification = i, project$filtered[[i]]$flags)), dir, "decontam_flags.csv")
  .wcsv(project$decontam$thresholds, dir, "decontam_thresholds.csv")
  .wcsv(project$decontam$classes, dir, "decontam_classes.csv")
  .wcsv(project$decontam$scores, dir, "decontam_scores.csv")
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
  .wcsv(project$confound$site, dir, "site_gradient.csv")
  # standard-format inputs for the independent verification
  st <- file.path(dir, "standard")
  smp <- project$samples; smp$group <- as.character(smp$group)
  .wtsv(smp[, c("sample_code", "group", "is_control", "patient", "batch", "dna_conc")], file.path(st, "samples.tsv"))
  for (i in ids) {
    fo <- project$filtered[[i]]
    put <- function(tab, stem) {
      .wtsv(data.frame(feature = rownames(tab$counts), tab$counts, check.names = FALSE), file.path(st, paste0(stem, "_counts.tsv")))
      .wtsv(data.frame(feature = rownames(tab$lineage), tab$lineage, check.names = FALSE), file.path(st, paste0(stem, "_lineage.tsv")))
    }
    put(fo$raw_all, i)
    if (fo$method == "precomputed") put(attr(fo$raw_all, "decontaminated"), paste0(i, "_dec"))
    writeLines(fo$removed, file.path(st, paste0(i, "_removed.txt")))
  }
  f <- project$config$filter
  cfg <- project$config
  dec <- lapply(stats::setNames(ids, ids), function(i) {
    d <- .decontam_cfg(cfg, i)
    list(method = project$filtered[[i]]$method, threshold = d$threshold, levels = I(as.character(d$levels)),
         libraries = if (is.null(d$libraries)) NULL else I(as.character(unlist(d$libraries))))
  })
  jsonlite::write_json(list(groups = I(as.character(unlist(cfg$groups))), min_reads_taxon = f$min_reads_taxon,
    min_lib_reads = f$min_lib_reads, remove_genera = I(as.character(unlist(f$remove_genera))), high_load = cfg$high_load,
    top_n = cfg$top_n, enrichment_fold = cfg$enrichment_fold, fold_change = cfg$fold_change, seed = cfg$seed,
    methods = lapply(project$filtered, `[[`, "method"), decontam = dec,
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
