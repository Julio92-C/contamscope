.summary_one <- function(project, id) {
  cfg <- project$config; s <- project$samples; fo <- project$filtered[[id]]; N <- cfg$top_n; G <- cfg$groups
  .need_libs(fo, id, "cs_summary")
  a <- fo$analysis_libs
  grp <- as.character(s$group[match(a, s$sample_code)])
  pat <- s$patient[match(a, s$sample_code)]
  gm <- cs_rank(fo$filt, "genus", a)
  rel <- cs_rel(gm)
  depth <- colSums(fo$filt$counts[, a, drop = FALSE])
  cm <- if (length(fo$controls)) rowMeans(cs_rel(cs_rank(fo$raw, "genus", fo$controls))) else stats::setNames(numeric(0), character(0))
  cm[is.nan(cm)] <- 0
  zero <- stats::setNames(rep(0, nrow(rel)), rownames(rel))
  groups <- list(); by_group <- list(); top <- list(); beneath <- list(); sets <- list(); rs <- list()
  set.seed(cfg$seed)
  # Collapse each patient to one column before averaging, so someone who gave nine libraries does not
  # weigh nine times in their group's composition. Every mean, prevalence and top share below is
  # therefore per patient; `libraries`, `median_reads` and the detected-genus sets stay per library.
  pml <- lapply(stats::setNames(G, G), function(g) { l <- a[grp %in% g]; .by_patient(rel, l, pat[match(l, a)]) })
  np <- vapply(pml, ncol, 0L)
  n_min <- if (any(np > 0)) min(np[np > 0]) else 0L
  for (g in G) {
    l <- a[grp %in% g]
    pm <- pml[[g]]
    mr <- if (ncol(pm)) rowMeans(pm) else zero
    sets[[g]] <- rownames(gm)[rowSums(gm[, l, drop = FALSE]) > 0]
    by_group[[g]] <- data.frame(classification = id, group = g, genus = rownames(rel), mean_rel = unname(mr),
      prevalence = if (ncol(pm)) unname(rowMeans(pm > 0)) else 0,
      high_load_share = if (ncol(pm)) unname(rowMeans(pm > cfg$high_load)) else 0, stringsAsFactors = FALSE)
    o <- order(-mr)
    k <- seq_len(min(N, length(o)))
    top[[g]] <- data.frame(classification = id, group = g, rank = k, genus = rownames(rel)[o[k]],
                           mean_rel = unname(mr[o[k]]), stringsAsFactors = FALSE)
    kb <- seq.int(N + 1, length.out = max(0, min(N, length(o) - N)))
    if (length(kb)) {
      gb <- rownames(rel)[o[kb]]
      cmb <- ifelse(gb %in% names(cm), cm[gb], 0)
      beneath[[g]] <- data.frame(classification = id, group = g, rank = kb, genus = gb, mean_rel = unname(mr[o[kb]]),
        control_mean = unname(cmb), sample_enriched = unname(mr[o[kb]]) > 0 & unname(mr[o[kb]]) >= cfg$enrichment_fold * unname(cmb),
        stringsAsFactors = FALSE)
    }
    groups[[g]] <- data.frame(classification = id, group = g, libraries = length(l),
      patients = length(unique(stats::na.omit(pat[grp %in% g]))),
      median_reads = if (length(l)) stats::median(depth[l]) else NA_real_,
      genera = length(sets[[g]]), top_share = sum(utils::head(sort(mr, decreasing = TRUE), N)))
    # Draw patients, not libraries, so the interval reflects how much the top share moves when the
    # people change - the only variation a cohort of this shape has. Drawing with replacement at the
    # common size n_min gives the smallest group an interval too; sampling it without replacement
    # would just return the whole group and leave the comparison one-sided.
    if (ncol(pm) && n_min > 0) {
      draws <- replicate(200, sum(utils::head(sort(rowMeans(pm[, sample.int(ncol(pm), n_min, replace = TRUE), drop = FALSE]),
                                                     decreasing = TRUE), N)))
      rs[[g]] <- data.frame(classification = id, group = g, unit = "patient", n = n_min,
                            top_share = groups[[g]]$top_share,
                            lo = unname(stats::quantile(draws, 0.025)), hi = unname(stats::quantile(draws, 0.975)))
    }
  }
  pall <- .by_patient(rel, a, pat)
  allm <- rowMeans(pall); allp <- rowMeans(pall > 0)
  core <- Reduce(intersect, sets)
  core_df <- data.frame(classification = rep(id, length(core)), genus = core, mean_rel = unname(allm[core]), prevalence = unname(allp[core]),
                        score = unname(allm[core] * allp[core]), stringsAsFactors = FALSE)
  core_df <- core_df[order(-core_df$score), , drop = FALSE]
  memb <- vapply(G, function(g) rownames(gm) %in% sets[[g]], logical(nrow(gm)))
  if (!is.matrix(memb)) memb <- matrix(memb, nrow = nrow(gm))
  key <- apply(memb, 1, function(r) paste(G[r], collapse = " & "))
  tb <- table(key)
  inter <- data.frame(classification = id, groups = names(tb), genera = as.integer(tb), stringsAsFactors = FALSE)
  # comparison sets (e.g. outcome, with matched reference-group libraries of the same patients)
  csets <- list(); cgen <- list()
  for (cp in cfg$comparisons) {
    col <- s[[cp$column]][match(a, s$sample_code)]
    in_sub <- if (is.null(cp$subset_group)) rep(TRUE, length(a)) else grp %in% unlist(cp$subset_group)
    for (lv in unlist(cp$levels)) {
      add <- list()
      add[[lv]] <- a[in_sub & col %in% lv]
      if (isTRUE(cp$matched_normal)) {
        pts <- unique(stats::na.omit(pat[a %in% add[[lv]]]))
        add[[sprintf("%s (%s patients)", G[1], lv)]] <- a[grp %in% G[1] & pat %in% pts]
      }
      for (nm in names(add)) {
        l <- add[[nm]]
        csets[[length(csets) + 1]] <- data.frame(classification = id, comparison = cp$id, set = nm, libraries = length(l),
          patients = length(unique(stats::na.omit(pat[a %in% l]))), genera = sum(rowSums(gm[, l, drop = FALSE]) > 0))
        if (length(l)) cgen[[length(cgen) + 1]] <- data.frame(classification = id, comparison = cp$id, set = nm,
          genus = rownames(rel), mean_rel = unname(rowMeans(.by_patient(rel, l, pat[match(l, a)]))),
          stringsAsFactors = FALSE)
      }
    }
  }
  bind <- function(x) { if (!length(x)) return(NULL); y <- do.call(rbind, x); rownames(y) <- NULL; y }
  list(groups = bind(groups), by_group = bind(by_group), top = bind(top), beneath = bind(beneath), core = core_df,
       shared_all_but_last = length(Reduce(intersect, sets[G[-length(G)]])), intersections = inter,
       resampling = bind(rs), comparisons = bind(csets), comparison_genus = bind(cgen),
       rel = rel, libs = a, grp = grp)
}

#' Summarise composition per group
#'
#' Collapses each patient to one profile before averaging, then reports per group: top genera, prevalence, the
#' core (genera present in every group), the genera beneath the top, group intersections, balanced resampling of
#' the top share and the comparison sets.
#'
#' @param project A `cs_project` after [cs_filter()].
#' @return `project` with `project$summary`, a list named by classification; each element is a list with `groups`,
#'   `by_group`, `top`, `beneath`, `core`, `shared_all_but_last`, `intersections`, `resampling`, `comparisons`,
#'   `comparison_genus`, `rel` (relative abundances), `libs` and `grp`.
#' @export
cs_summary <- function(project) {
  .need(project, "filtered", "cs_summary", "cs_filter")
  ids <- names(project$filtered)
  project$summary <- stats::setNames(lapply(ids, function(id) .summary_one(project, id)), ids)
  project
}
