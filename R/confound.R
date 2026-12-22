.patient_check <- function(st, smi, s, cfg) {
  a <- smi$libs; grp <- smi$grp; ref <- cfg$groups[1]
  pat <- s$patient[match(a, s$sample_code)]; bat <- s$batch[match(a, s$sample_code)]
  x <- if (st$genus %in% rownames(smi$rel)) smi$rel[st$genus, ] else stats::setNames(rep(0, length(a)), a)
  ing <- grp %in% st$group; inr <- grp %in% ref
  lib_val <- function(w) if (st$type == "subset") mean(x[w] > cfg$high_load) else mean(x[w])
  pat_val <- function(w) {
    if (all(is.na(pat[w]))) return(NA_real_)
    if (st$type == "subset") mean(tapply(x[w] > cfg$high_load, pat[w], any)) else mean(tapply(x[w], pat[w], mean))
  }
  rule <- function(g, r) if (st$type == "subset") g >= 0.1 && g >= cfg$fold_change * max(r, 1e-9)
                         else g > 0 && g >= cfg$fold_change * max(r, 1e-9)
  pg <- pat_val(ing); pr <- pat_val(inr)
  holds_pp <- if (is.na(pg) || is.na(pr)) NA else rule(pg, pr)
  sig <- if (st$type == "subset") as.numeric(x[ing] > cfg$high_load) * x[ing] else x[ing]
  kp <- !is.na(pat[ing]); kb <- !is.na(bat[ing])
  sig_p <- sum(sig[kp]); sig_b <- sum(sig[kb])
  tp <- if (!any(kp) || sig_p == 0) NULL else sort(tapply(sig[kp], pat[ing][kp], sum), decreasing = TRUE)
  tb <- if (!any(kb) || sig_b == 0) NULL else sort(tapply(sig[kb], bat[ing][kb], sum), decreasing = TRUE)
  top_patient_share <- if (is.null(tp)) NA_real_ else unname(tp[1] / sig_p)
  tb_sig <- if (is.null(tb)) NA_real_ else unname(tb[1] / sig_b)
  tb_lib <- if (is.null(tb)) NA_real_ else mean(bat[ing][kb] == names(tb)[1])
  data.frame(statement = st$statement, type = st$type, genus = st$genus, group = st$group,
    library_level = lib_val(ing), patient_level = pg, holds_per_patient = holds_pp,
    top_patient = if (is.null(tp)) NA_character_ else names(tp)[1], top_patient_share = top_patient_share,
    top_batch = if (is.null(tb)) NA_character_ else names(tb)[1], top_batch_signal_share = tb_sig,
    top_batch_library_share = tb_lib,
    patient_clustered = isFALSE(holds_pp) || isTRUE(top_patient_share >= 0.5),
    batch_concentrated = isTRUE(tb_sig - tb_lib >= 0.4), stringsAsFactors = FALSE)
}

.bray <- function(u, v) { d <- sum(abs(u - v)); t <- sum(u + v); if (t > 0) d / t else NA_real_ }

# A paired cohort gives each patient a library on both sides of the comparison. Contrasting the
# groups as wholes throws that away and lets the result follow whichever patients fell into each
# group; within each patient it cannot. Counts, not a verdict: the threshold is the reader's.
.paired_check <- function(st, smi, s, cfg) {
  a <- smi$libs; grp <- smi$grp; ref <- cfg$groups[1]
  if (identical(as.character(st$group), as.character(ref))) return(NULL)
  pat <- s$patient[match(a, s$sample_code)]
  x <- if (st$genus %in% rownames(smi$rel)) smi$rel[st$genus, ] else stats::setNames(rep(0, length(a)), a)
  val <- function(p, gg) {
    w <- grp %in% gg & pat %in% p & !is.na(pat)
    if (!any(w)) return(NA_real_)
    if (st$type == "subset") mean(x[w] > cfg$high_load) else mean(x[w])
  }
  both <- sort(intersect(unique(pat[grp %in% st$group & !is.na(pat)]), unique(pat[grp %in% ref & !is.na(pat)])))
  if (!length(both)) return(NULL)
  vg <- vapply(both, val, 0, gg = st$group); vr <- vapply(both, val, 0, gg = ref)
  ok <- is.finite(vg) & is.finite(vr); vg <- vg[ok]; vr <- vr[ok]
  if (!length(vg)) return(NULL)
  higher <- sum(vg > vr); lower <- sum(vg < vr)
  data.frame(statement = st$statement, type = st$type, genus = st$genus, group = st$group, reference = ref,
    patients_paired = length(vg), patients_higher = higher, patients_lower = lower,
    patients_tied = sum(vg == vr),
    patients_meeting_fold = sum(vg > 0 & vg >= cfg$fold_change * pmax(vr, 1e-9)),
    p_sign = if (higher + lower > 0) stats::binom.test(higher, higher + lower, 0.5)$p.value else NA_real_,
    direction_consistent = higher > lower, stringsAsFactors = FALSE)
}

# Is a patient's own pair more alike than two different patients' samples? If not, the sample types
# differ more than the people do, and pairing buys nothing.
.paired_similarity <- function(smi, s, cfg) {
  a <- smi$libs; grp <- smi$grp; ref <- cfg$groups[1]
  pat <- s$patient[match(a, s$sample_code)]
  rows <- list()
  for (g in setdiff(cfg$groups, ref)) {
    both <- sort(intersect(unique(pat[grp %in% g & !is.na(pat)]), unique(pat[grp %in% ref & !is.na(pat)])))
    if (length(both) < 3) next
    prof <- function(p, gg) rowMeans(smi$rel[, a[grp %in% gg & pat %in% p], drop = FALSE])
    A <- vapply(both, prof, numeric(nrow(smi$rel)), gg = g)
    B <- vapply(both, prof, numeric(nrow(smi$rel)), gg = ref)
    ii <- seq_along(both)
    within <- vapply(ii, function(i) .bray(A[, i], B[, i]), 0)
    # Each patient contributes one own-pair distance and one summary of their distances to everyone
    # else, and the two are compared patient by patient. An unpaired test here would be wrong twice
    # over: the between-patient distances are not independent of each other (every pair shares an
    # endpoint), and it throws away the pairing that is the whole point of the design.
    between <- vapply(ii, function(i)
      stats::median(vapply(setdiff(ii, i), function(j) .bray(A[, i], B[, j]), 0), na.rm = TRUE), 0)
    ok <- is.finite(within) & is.finite(between)
    rows[[length(rows) + 1]] <- data.frame(group = g, reference = ref, patients_paired = length(both),
      median_within_patient = stats::median(within[ok], na.rm = TRUE),
      median_between_patient = stats::median(between[ok], na.rm = TRUE),
      patients_closer_to_own = sum(within[ok] < between[ok]),
      p = tryCatch(suppressWarnings(stats::wilcox.test(within[ok], between[ok], paired = TRUE)$p.value),
                   error = function(e) NA_real_),
      stringsAsFactors = FALSE)
  }
  if (length(rows)) do.call(rbind, rows) else NULL
}

# A library from a patient who gave several is not an independent observation, so the permutation has
# to respect the cluster. This mirrors MERIDIAN's R/utils_cluster_perm.R, which the rest of this
# project's statistics already use, so the two report the same kind of p for the same design:
#   "within"  the variable changes inside a cluster (sample type, run) - labels are shuffled only
#             among each cluster's own libraries, which is the within-subject null;
#   "between" the variable is a property of the cluster (sex, a diagnosis) - whole clusters' labels
#             are shuffled, so the effective sample size is the number of clusters, not of libraries.
# Unequal cluster sizes are fine, which is why the labels are permuted and the statistic recomputed
# rather than handing vegan a permutation of the rows: permute::how(plots=) would require balanced
# plots, and a clinical cohort never has them.
.cluster_design <- function(groups, clusters) {
  if (any(tapply(as.character(groups), clusters, function(g) length(unique(g)) > 1))) "within" else "between"
}

# nperm x n matrix of integer-coded labels under the design above
.cluster_labels <- function(groups, clusters, nperm, seed, design) {
  lev <- sort(unique(groups)); g0 <- match(groups, lev)
  out <- matrix(0L, nperm, length(g0))
  set.seed(seed)
  if (design == "within") {
    ix <- split(seq_along(g0), clusters)
    ix <- ix[lengths(ix) > 1]                       # a single-library cluster is not exchangeable
    for (b in seq_len(nperm)) {
      lab <- g0
      for (k in ix) lab[k] <- lab[k][sample.int(length(k))]
      out[b, ] <- lab
    }
  } else {
    ids <- unique(clusters); cg <- g0[match(ids, clusters)]; pos <- match(clusters, ids)
    for (b in seq_len(nperm)) out[b, ] <- cg[sample.int(length(ids))][pos]
  }
  list(observed = g0, perms = out, design = design, n_clusters = length(unique(clusters)))
}

# Pseudo-F and R2 for a one-factor design (McArdle & Anderson 2001); matches adonis2's d ~ group
.pseudo_F <- function(D2, g) {
  N <- nrow(D2); n <- tabulate(g, nbins = max(g)); ok <- n > 0; k <- sum(ok)
  if (k < 2 || N <= k) return(list(F = NA_real_, R2 = NA_real_))
  sst <- sum(D2) / (2 * N)
  ssw <- sum(vapply(which(ok), function(j) { i <- which(g == j); sum(D2[i, i]) / (2 * n[j]) }, 0))
  list(F = ((sst - ssw) / (k - 1)) / (ssw / (N - k)), R2 = (sst - ssw) / sst)
}

.cluster_p <- function(obs, null) (1 + sum(null >= obs - 1e-10 * max(1, abs(obs)), na.rm = TRUE)) /
                                  (sum(!is.na(null)) + 1)

#' Screen for confounding
#'
#' Re-tests the `fold` and `subset` statements from [cs_robust()] per patient (collapsing each patient's libraries,
#' and flagging a signal that rests on one patient or one batch), within patients who gave both the group and the
#' reference group (paired), and tests paired similarity. It also runs the variance screen (R2 and a permutation p
#' per variable) with cluster-restricted permutations, and, when a site is configured and [cs_decontam()] has been run, compares proximal
#' and distal sites.
#'
#' @param project A `cs_project` after [cs_robust()].
#' @param permutations Number of permutations.
#' @return `project` with `project$confound`, a list of `variance`, `per_patient`, `paired`, `paired_similarity`,
#'   `site` (each a data frame, or `NULL` when it does not apply) and `notes` (character).
#' @export
cs_confound <- function(project, permutations = 999) {
  .need(project, "summary", "cs_confound", "cs_summary")
  .need(project, "robust", "cs_confound", "cs_robust")
  cfg <- project$config; s <- project$samples
  ccol <- if (!is.null(cfg$cluster) && cfg$cluster %in% names(s)) cfg$cluster else "patient"
  vars <- intersect(unique(c("group", "batch", "run", "patient", ccol, unlist(cfg$variables))), names(s))
  var_rows <- list(); notes <- character()
  for (id in names(project$summary)) {
    smi <- project$summary[[id]]; a <- smi$libs
    pat_a <- s$patient[match(a, s$sample_code)]
    cl_a <- .pat_key(a, s[[ccol]][match(a, s$sample_code)])
    D2 <- as.matrix(vegan::vegdist(t(smi$rel), method = "bray"))^2
    for (v in vars) {
      val <- s[[v]][match(a, s$sample_code)]
      if (is.factor(val)) val <- as.character(val)
      ok <- !is.na(val)
      if (sum(ok) < 5 || length(unique(val[ok])) < 2) next
      gv <- as.character(val[ok]); cv <- cl_a[ok]
      # the cluster column is the thing being tested in its own row: restricting by it would make
      # every permutation return the same partition, so that row is left unrestricted
      design <- if (identical(v, ccol) || length(unique(cv)) < 3) "unrestricted" else .cluster_design(gv, cv)
      pl <- if (design == "unrestricted")
              .cluster_labels(gv, as.character(seq_along(gv)), permutations, cfg$seed, "between")
            else .cluster_labels(gv, cv, permutations, cfg$seed, design)
      Dx <- D2[ok, ok]
      obs <- .pseudo_F(Dx, pl$observed)
      if (!is.finite(obs$F) || !is.finite(obs$R2)) {
        notes <- c(notes, sprintf("%s: variance screen skipped %s (non-finite F or R2)", id, v))
        next
      }
      null <- apply(pl$perms, 1, function(g) .pseudo_F(Dx, g)$F)
      n_ex <- if (design == "within") sum(vapply(split(gv, cv), function(z) length(unique(z)) > 1, TRUE))
              else length(unique(cv))
      if (n_ex < 3)
        notes <- c(notes, sprintf("%s: %s has only %d exchangeable units under the %s design, so its p is coarse",
                                  id, v, n_ex, design))
      var_rows[[length(var_rows) + 1]] <- data.frame(classification = id, variable = v, n = sum(ok),
                                                     clusters = pl$n_clusters,
                                                     patients = length(unique(stats::na.omit(pat_a[ok]))),
                                                     permutation = design, r2 = obs$R2,
                                                     p = .cluster_p(obs$F, null))
    }
  }
  grid <- project$robust$grid
  sts <- grid[grid$type %in% c("fold", "subset"), c("statement", "type", "genus", "group"), drop = FALSE]
  pp <- list(); pr <- list()
  for (i in seq_len(nrow(sts))) for (id in names(project$summary)) {
    r <- .patient_check(as.list(sts[i, ]), project$summary[[id]], s, cfg)
    r$classification <- id
    pp[[length(pp) + 1]] <- r
    q <- .paired_check(as.list(sts[i, ]), project$summary[[id]], s, cfg)
    if (!is.null(q)) { q$classification <- id; pr[[length(pr) + 1]] <- q }
  }
  ps <- list()
  for (id in names(project$summary)) {
    q <- .paired_similarity(project$summary[[id]], s, cfg)
    if (!is.null(q)) { q$classification <- id; ps[[length(ps) + 1]] <- q }
  }
  site <- NULL
  if (!is.null(cfg$site$proximal) && !all(is.na(s$site)) && !is.null(project$decontam)) {
    rows <- list()
    for (id in names(project$summary)) {
      smi <- project$summary[[id]]; cl <- project$decontam$classes
      te <- intersect(cl$genus[cl$classification == id & cl$class == "sample-enriched"], rownames(smi$rel))
      x <- colSums(smi$rel[te, , drop = FALSE])
      st_ <- s$site[match(smi$libs, s$sample_code)]
      known <- !is.na(st_)
      prox <- known & st_ %in% unlist(cfg$site$proximal)
      dist <- known & !(st_ %in% unlist(cfg$site$proximal))
      for (g in cfg$groups) {
        w <- smi$grp %in% g
        if (sum(w & prox) < 3 || sum(w & dist) < 3) next
        rows[[length(rows) + 1]] <- data.frame(classification = id, group = g, proximal_n = sum(w & prox),
          distal_n = sum(w & dist), proximal_mean = mean(x[w & prox]), distal_mean = mean(x[w & dist]),
          p = suppressWarnings(stats::wilcox.test(x[w & prox], x[w & dist])$p.value))
      }
    }
    if (length(rows)) site <- do.call(rbind, rows)
  }
  per_patient <- if (length(pp)) do.call(rbind, pp) else NULL
  if (!is.null(per_patient)) per_patient <- per_patient[, c("statement", "type", "genus", "group", "classification",
                                                            setdiff(names(per_patient), c("statement", "type", "genus", "group", "classification")))]
  paired <- if (length(pr)) do.call(rbind, pr) else NULL
  if (!is.null(paired)) paired <- paired[, c("statement", "type", "genus", "group", "reference", "classification",
                                             setdiff(names(paired), c("statement", "type", "genus", "group",
                                                                      "reference", "classification")))]
  paired_similarity <- if (length(ps)) do.call(rbind, ps) else NULL
  if (is.null(paired)) notes <- c(notes, "no paired contrast: no patient has libraries in both a group and the reference group")
  project$confound <- list(variance = if (length(var_rows)) do.call(rbind, var_rows) else NULL,
                           per_patient = per_patient, paired = paired,
                           paired_similarity = paired_similarity, site = site, notes = notes)
  project
}
