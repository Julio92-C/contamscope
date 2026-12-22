.bc <- function(a, b) sum(abs(a - b)) / max(sum(a + b), 1e-12)

.align2 <- function(A, B) {
  u <- union(rownames(A), rownames(B))
  fill <- function(M) { X <- matrix(0, length(u), ncol(M), dimnames = list(u, colnames(M))); X[rownames(M), ] <- M; X }
  list(fill(A), fill(B))
}

.holds <- function(st, smi, cfg) {
  bg <- smi$by_group; ref <- cfg$groups[1]
  val <- function(col, g) { v <- bg[[col]][bg$group == g & bg$genus %in% st$genus]; if (length(v)) v[1] else 0 }
  switch(st$type,
    top = st$genus %in% smi$top$genus[smi$top$group == st$group],
    dominance = smi$groups$group[which.max(smi$groups$top_share)] == st$group,
    fold = val("mean_rel", st$group) > 0 && val("mean_rel", st$group) >= cfg$fold_change * max(val("mean_rel", ref), 1e-9),
    subset = val("high_load_share", st$group) >= 0.1 &&
      val("high_load_share", st$group) >= cfg$fold_change * max(val("high_load_share", ref), 1e-9))
}

.verdict <- function(holds, platform) {
  if (all(holds)) return("robust")
  if (!any(holds)) return("not reproduced")
  ok <- vapply(split(holds, platform), all, TRUE)
  if (sum(ok) == 1) return(paste(names(ok)[ok], "only"))
  "classification-dependent"
}

.statements <- function(project, principal) {
  cfg <- project$config; G <- cfg$groups; ref <- G[1]; out <- list()
  add <- function(type, genus, group, text) out[[text]] <<- list(type = type, genus = genus, group = group, statement = text)
  for (p in principal) {
    smi <- project$summary[[p]]; bg <- smi$by_group
    for (gn in utils::head(smi$top$genus[smi$top$group == ref], 3))
      add("top", gn, ref, sprintf("%s among the top %d genera of %s", gn, cfg$top_n, ref))
    dom <- smi$groups$group[which.max(smi$groups$top_share)]
    add("dominance", NA_character_, dom, sprintf("%s more dominated by its top %d genera than any other group", dom, cfg$top_n))
    for (g in G[-1]) for (gn in bg$genus[bg$group == g & bg$mean_rel >= 0.01]) {
      st <- list(genus = gn, group = g)
      if (.holds(c(st, type = "fold"), smi, cfg))
        add("fold", gn, g, sprintf("%s at least %gx higher in %s than in %s", gn, cfg$fold_change, g, ref))
      if (.holds(c(st, type = "subset"), smi, cfg))
        # "average", not "carry": high_load_share is now the share of patients whose own mean across
        # their libraries clears the cut. The per-patient check re-tests the looser reading - a
        # patient counts if any single library clears it - so the two must not read the same.
        add("subset", gn, g, sprintf("more %s than %s patients average > %g%% %s", g, ref, 100 * cfg$high_load, gn))
    }
  }
  out
}

#' Check robustness across classifications
#'
#' Turns the summary into statements (for example "genus X is at least 2x higher in group A than B"; the types are
#' `top`, `dominance`, `fold` and `subset`), built from the first classification of each platform, and checks each
#' across every classification. The verdict is `"robust"`, `"not reproduced"`, `"<platform> only"` or
#' `"classification-dependent"`. It also measures agreement between classifications of the same platform and
#' between platforms.
#'
#' @param project A `cs_project` after [cs_summary()].
#' @return `project` with `project$robust`, a list of `grid` (one row per statement, with a logical column per
#'   classification and the verdict), `agreement` (one row per classification: the mean, over the other classifications of the
#'   same platform, of each one's per-library median Bray-Curtis distance) and
#'   `cross` (comparison with the reference classification across platforms, or `NULL` with a single platform).
#' @export
cs_robust <- function(project) {
  .need(project, "summary", "cs_robust", "cs_summary")
  cfg <- project$config; sm <- project$summary; ids <- names(sm)
  plat <- vapply(ids, function(i) as.character(cs_meta(project$tables[[i]], "platform")), "")
  principal <- ids[!duplicated(plat)]
  st <- .statements(project, principal)
  grid <- do.call(rbind, lapply(st, function(x) {
    h <- vapply(ids, function(i) .holds(x, sm[[i]], cfg), TRUE)
    data.frame(statement = x$statement, type = x$type, genus = x$genus, group = x$group, t(h),
               verdict = .verdict(h, plat), check.names = FALSE, stringsAsFactors = FALSE)
  }))
  rownames(grid) <- NULL
  agreement <- do.call(rbind, lapply(ids, function(i) {
    others <- ids[plat == plat[i] & ids != i]
    if (!length(others)) return(data.frame(classification = i, platform = plat[i], median_bray_curtis = NA_real_, libraries = 0))
    libs <- Reduce(intersect, lapply(c(i, others), function(x) sm[[x]]$libs))
    v <- vapply(others, function(o) {
      ab <- .align2(sm[[i]]$rel[, libs, drop = FALSE], sm[[o]]$rel[, libs, drop = FALSE])
      stats::median(vapply(libs, function(k) .bc(ab[[1]][, k], ab[[2]][, k]), 0))
    }, 0)
    data.frame(classification = i, platform = plat[i], median_bray_curtis = mean(v), libraries = length(libs))
  }))
  cross <- list()
  up <- unique(plat)
  if (length(up) > 1) for (k in seq_along(up)[-1]) {
    ref_id <- principal[1]
    for (i in ids[plat == up[k]]) {
      libs <- intersect(sm[[ref_id]]$libs, sm[[i]]$libs)
      if (length(libs) < 3) next
      A <- sm[[ref_id]]$rel[, libs, drop = FALSE]; B <- sm[[i]]$rel[, libs, drop = FALSE]
      sh <- intersect(rownames(A)[rowSums(A > 0) > 0], rownames(B)[rowSums(B > 0) > 0])
      ab <- .align2(A, B)
      pairs <- expand.grid(x = seq_along(libs), y = seq_along(libs))
      pairs <- pairs[pairs$x != pairs$y, ]
      if (nrow(pairs) > 2000) pairs <- pairs[round(seq(1, nrow(pairs), length.out = 2000)), ]
      cross[[i]] <- data.frame(reference = ref_id, classification = i, paired_libraries = length(libs),
        shared_genera = length(sh),
        spearman_rho = suppressWarnings(stats::cor(rowMeans(A[sh, , drop = FALSE]), rowMeans(B[sh, , drop = FALSE]), method = "spearman")),
        bray_curtis_paired = stats::median(vapply(seq_along(libs), function(j) .bc(ab[[1]][, j], ab[[2]][, j]), 0)),
        bray_curtis_unpaired = stats::median(mapply(function(x, y) .bc(ab[[1]][, x], ab[[2]][, y]), pairs$x, pairs$y)))
    }
  }
  project$robust <- list(grid = grid, agreement = agreement,
                         cross = if (length(cross)) do.call(rbind, unname(cross)) else NULL)
  project
}
