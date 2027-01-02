#' Check a project before analysis
#'
#' Collects every problem and stops with the full list, so one call shows everything to fix: a group with no library
#' in the sample sheet, no negative controls, comparison or variable columns missing from the sample sheet, a site
#' setting without a site column, a classification with no bacterial or archaeal taxa or no genus assignments, no
#' negative control in an output, a `precomputed` decontam method without a decontaminated table, `batch: true`
#' decontam or SCRuB settings that cannot run (no batch column, libraries without a batch, a batch with fewer than
#' two libraries), a comparison whose `subset_group` is not one of the groups, and SCRuB enabled without the SCRuB package or on a precomputed table. Conditions that do not stop
#' the analysis are reported as warnings instead: a group missing from one output, a negative control without reads
#' (it counts in the control prevalence, not in the control mean shares), a batch without a negative control, and an
#' optional column (`patient`, `batch`, `dna_conc`) that is entirely missing, so that check is skipped.
#'
#' @param project A `cs_project` from [cs_read()].
#' @return `project`, invisibly, with the warnings also appended to `project$notes`. The function stops, with
#'   an error listing the problems, if any are found.
#' @export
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
    ctl <- colnames(tab$counts)[m$is_control %in% TRUE]
    gr <- colSums(cs_rank(cs_rows(tab, tab$lineage$domain %in% c("Bacteria", "Archaea")), "genus", ctl))
    if (any(gr == 0))
      warns <- c(warns, sprintf("%s: %d of %d negative controls without reads assigned to a genus (%s): counted in the control prevalence, left out of the control mean shares",
                                id, sum(gr == 0), length(ctl), paste(ctl[gr == 0], collapse = ", ")))
    for (g in cfg$groups) if (!any(m$group %in% g)) warns <- c(warns, sprintf("%s: group '%s' has no library in this output", id, g))
    if (.decontam_cfg(cfg, id)$method == "precomputed" && is.null(attr(tab, "decontaminated")))
      errs <- c(errs, sprintf("%s: decontam method 'precomputed' needs a decontaminated table (adapter option decontaminated: true)", id))
    dcc <- .decontam_cfg(cfg, id)
    if (isTRUE(dcc$batch) && dcc$method %in% c("auto", "prevalence", "combined")) {
      if (all(is.na(s$batch))) {
        errs <- c(errs, sprintf("%s: decontam batch: true needs a batch column (columns$batch) in the sample sheet %s", id, sheet))
      } else {
        # the libraries decontam scores (as in the filter): grouped samples + controls, or every library
        dl <- if (identical(dcc$libraries, "all")) colnames(tab$counts) else colnames(tab$counts)[!is.na(m$group) | m$is_control]
        b <- s$batch[match(dl, s$sample_code)]; ctl <- s$is_control[match(dl, s$sample_code)]
        if (anyNA(b)) {
          errs <- c(errs, sprintf("%s: decontam batch: true but %d librar%s no batch: %s", id, sum(is.na(b)),
                                  if (sum(is.na(b)) == 1) "y has" else "ies have", paste(utils::head(dl[is.na(b)], 5), collapse = ", ")))
        } else {
          n <- table(b)
          for (k in names(n)[n < 2]) errs <- c(errs, sprintf("%s: batch %s has %d library; decontam needs at least 2 per batch", id, k, n[[k]]))
          for (k in setdiff(names(n), unique(b[ctl])))
            warns <- c(warns, sprintf("%s: batch %s has no negative control: decontam's prevalence test is not scored in it (frequency only)", id, k))
        }
      }
    }
  }
  sc <- cfg$filter$scrub
  if (isTRUE(sc$enabled)) {
    if (!requireNamespace("SCRuB", quietly = TRUE))
      errs <- c(errs, "filter$scrub needs the SCRuB package (remotes::install_github('Shenhav-and-Korem-labs/SCRuB'))")
    pre <- names(project$tables)[vapply(names(project$tables), function(i) .decontam_cfg(cfg, i)$method == "precomputed", TRUE)]
    for (i in pre) errs <- c(errs, sprintf("%s: SCRuB cannot run on a precomputed (already decontaminated) table", i))
    if (isTRUE(sc$batch)) {
      if (all(is.na(s$batch))) {
        errs <- c(errs, sprintf("scrub batch: true needs a batch column (columns$batch) in the sample sheet %s", sheet))
      } else {
        b <- s$batch[s$is_control | !is.na(s$group)]
        for (k in setdiff(unique(stats::na.omit(b)), unique(s$batch[s$is_control])))
          warns <- c(warns, sprintf("batch %s has no negative control: SCRuB leaves it unchanged", k))
      }
    }
  }
  opt <- c(patient = "per-patient checks", batch = "batch checks",
           dna_conc = "decontam combined method (frequency on DNA concentration)")
  for (k in names(opt)) if (all(is.na(s[[k]]))) warns <- c(warns, sprintf("no %s column: %s skipped", k, opt[[k]]))
  if (length(errs)) stop("cs_check found problems:\n- ", paste(errs, collapse = "\n- "), call. = FALSE)
  for (w in warns) warning(w, call. = FALSE)
  project$notes <- c(project$notes, warns)
  invisible(project)
}
