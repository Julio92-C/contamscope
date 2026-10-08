cs_check <- function(project) {
  cfg <- project$config; s <- project$samples
  errs <- character(0); warns <- character(0)
  for (g in cfg$groups) if (!any(s$group %in% g)) errs <- c(errs, sprintf("group '%s' has no library in the sample sheet", g))
  if (!any(s$is_control)) errs <- c(errs, "no negative controls in the sample sheet (columns$is_control)")
  sheet <- cs_path(cfg, cfg$sample_sheet)
  for (cp in cfg$comparisons) {
    if (!is.null(cp$column) && !cp$column %in% names(s))
      errs <- c(errs, sprintf("comparison '%s': column '%s' not found in the sample sheet %s", cp$id, cp$column, sheet))
    for (g in setdiff(as.character(unlist(cp$subset_group)), cfg$groups))
      errs <- c(errs, sprintf("comparison '%s': subset_group '%s' is not one of the groups (%s)", cp$id, g, paste(cfg$groups, collapse = ", ")))
  }
  for (v in setdiff(as.character(unlist(cfg$variables)), names(s)))
    errs <- c(errs, sprintf("variable '%s' not found in the sample sheet %s", v, sheet))
  if (!is.null(cfg$site) && is.null(cfg$columns$site))
    errs <- c(errs, sprintf("site is set but columns$site names no column of the sample sheet %s", sheet))
  for (id in names(project$tables)) {
    tab <- project$tables[[id]]
    if (!any(tab$lineage$domain %in% c("Bacteria", "Archaea"))) {
      errs <- c(errs, sprintf("%s: no bacterial or archaeal taxa - check the taxonomy file", id))
    } else if (all(is.na(tab$lineage$genus))) {
      errs <- c(errs, sprintf("%s: no taxon is assigned to a genus - check the taxonomy file", id))
    }
    m <- s[match(colnames(tab$counts), s$sample_code), ]
    if (!any(m$is_control)) errs <- c(errs, sprintf("%s: none of the negative controls is in this output", id))
    for (g in cfg$groups) if (!any(m$group %in% g)) warns <- c(warns, sprintf("%s: group '%s' has no library in this output", id, g))
    if (.decontam_cfg(cfg, id)$method == "precomputed" && is.null(attr(tab, "decontaminated")))
      errs <- c(errs, sprintf("%s: decontam method 'precomputed' needs a decontaminated table (adapter option decontaminated: true)", id))
  }
  opt <- c(patient = "per-patient checks", batch = "batch checks",
           dna_conc = "decontam combined method (frequency on DNA concentration)")
  for (k in names(opt)) if (all(is.na(s[[k]]))) warns <- c(warns, sprintf("no %s column: %s skipped", k, opt[[k]]))
  if (length(errs)) stop("cs_check found problems:\n- ", paste(errs, collapse = "\n- "), call. = FALSE)
  for (w in warns) warning(w, call. = FALSE)
  project$notes <- c(project$notes, warns)
  invisible(project)
}
