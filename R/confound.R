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
    between <- unlist(lapply(ii, function(i) vapply(setdiff(ii, i), function(j) .bray(A[, i], B[, j]), 0)))
    rows[[length(rows) + 1]] <- data.frame(group = g, reference = ref, patients_paired = length(both),
      median_within_patient = stats::median(within, na.rm = TRUE),
      median_between_patient = stats::median(between, na.rm = TRUE),
      p = tryCatch(suppressWarnings(stats::wilcox.test(within, between)$p.value), error = function(e) NA_real_),
      stringsAsFactors = FALSE)
  }
  if (length(rows)) do.call(rbind, rows) else NULL
}

# A library from a patient who gave several is not an independent observation, so the test has to
# respect the patient. Three cases:
#   "within patient"  the variable changes inside a patient (sample type, run) - permute it inside
#                     each patient, which is the paired test;
#   "patient means"   the variable is a property of the patient (sex, a diagnosis) - no permutation
#                     inside a patient can change it, so the patient becomes the observation and its
#                     libraries are averaged into one profile;
#   "unrestricted"    patient identity itself, which is the thing being tested.
# Permuting libraries freely, as an unstratified call does, borrows power from replicates and returns
# a p that is too small. (permute's own whole-plot permutation is not an option here: it requires
# every plot to hold the same number of observations, and a clinical cohort never does.)
.perm_scheme <- function(v, key, variable) {
  if (identical(variable, "patient") || length(unique(key)) < 3) return("unrestricted")
  if (sum(vapply(split(v, key), function(z) length(unique(z)) > 1, TRUE)) >= 2) return("within patient")
  "patient means"
}

cs_confound <- function(project, permutations = 999) {
  .need(project, "summary", "cs_confound", "cs_summary")
  .need(project, "robust", "cs_confound", "cs_robust")
  cfg <- project$config; s <- project$samples
  vars <- intersect(c("group", "batch", "run", "patient", unlist(cfg$variables)), names(s))
  var_rows <- list(); notes <- character()
  for (id in names(project$summary)) {
    smi <- project$summary[[id]]; a <- smi$libs
    pat_a <- s$patient[match(a, s$sample_code)]
    D <- as.matrix(vegan::vegdist(t(smi$rel), method = "bray"))
    for (v in vars) {
      val <- s[[v]][match(a, s$sample_code)]
      if (is.factor(val)) val <- as.character(val)
      ok <- !is.na(val)
      if (sum(ok) < 5 || length(unique(val[ok])) < 2) next
      key <- .pat_key(a[ok], pat_a[ok])
      scheme <- .perm_scheme(val[ok], key, v)
      if (scheme == "patient means") {
        pm <- .by_patient(smi$rel, a[ok], pat_a[ok])
        pv_ <- vapply(split(val[ok], key), function(z) z[1], val[ok][1])[colnames(pm)]
        if (ncol(pm) < 5 || length(unique(pv_)) < 2) {
          notes <- c(notes, sprintf("%s: variance screen skipped %s (fewer than 5 patients, or one level)", id, v))
          next
        }
        Dx <- vegan::vegdist(t(pm), method = "bray")
        dat <- data.frame(x = if (is.numeric(pv_)) pv_ else factor(pv_))
        ctrl <- permutations; n_unit <- ncol(pm)
      } else {
        Dx <- stats::as.dist(D[ok, ok])
        dat <- data.frame(x = if (is.numeric(val)) val[ok] else factor(val[ok]))
        ctrl <- if (scheme == "within patient") permute::how(blocks = factor(key), nperm = permutations) else permutations
        n_unit <- sum(ok)
      }
      np <- tryCatch(permute::numPerms(n_unit, ctrl), error = function(e) NA_real_)
      if (is.finite(np) && np < 20)
        notes <- c(notes, sprintf("%s: %s allows only %s %s permutations, so its p is coarse",
                                  id, v, format(np), scheme))
      set.seed(cfg$seed)
      fit <- tryCatch(suppressWarnings(vegan::adonis2(Dx ~ x, data = dat, permutations = ctrl)),
                      error = function(e) {
                        notes <<- c(notes, sprintf("%s: variance screen skipped %s (%s)", id, v, conditionMessage(e)))
                        NULL
                      })
      if (is.null(fit)) next
      r2 <- fit$R2[1]; pv <- fit$`Pr(>F)`[1]
      if (!is.finite(r2) || !is.finite(pv)) {
        notes <- c(notes, sprintf("%s: variance screen skipped %s (non-finite R2 or p)", id, v))
        next
      }
      var_rows[[length(var_rows) + 1]] <- data.frame(classification = id, variable = v, n = n_unit,
                                                     patients = length(unique(stats::na.omit(pat_a[ok]))),
                                                     permutation = scheme, r2 = r2, p = pv)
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
