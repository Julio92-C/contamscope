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

cs_confound <- function(project, permutations = 999) {
  .need(project, "summary", "cs_confound", "cs_summary")
  .need(project, "robust", "cs_confound", "cs_robust")
  cfg <- project$config; s <- project$samples
  vars <- intersect(c("group", "batch", "run", "patient", unlist(cfg$variables)), names(s))
  var_rows <- list(); notes <- character()
  for (id in names(project$summary)) {
    smi <- project$summary[[id]]; a <- smi$libs
    D <- as.matrix(vegan::vegdist(t(smi$rel), method = "bray"))
    for (v in vars) {
      val <- s[[v]][match(a, s$sample_code)]
      if (is.factor(val)) val <- as.character(val)
      ok <- !is.na(val)
      if (sum(ok) < 5 || length(unique(val[ok])) < 2) next
      dat <- data.frame(x = if (is.numeric(val)) val[ok] else factor(val[ok]))
      set.seed(cfg$seed)
      fit <- tryCatch(vegan::adonis2(stats::as.dist(D[ok, ok]) ~ x, data = dat, permutations = permutations),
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
      var_rows[[length(var_rows) + 1]] <- data.frame(classification = id, variable = v, n = sum(ok),
                                                     r2 = r2, p = pv)
    }
  }
  grid <- project$robust$grid
  sts <- grid[grid$type %in% c("fold", "subset"), c("statement", "type", "genus", "group"), drop = FALSE]
  pp <- list()
  for (i in seq_len(nrow(sts))) for (id in names(project$summary)) {
    r <- .patient_check(as.list(sts[i, ]), project$summary[[id]], s, cfg)
    r$classification <- id
    pp[[length(pp) + 1]] <- r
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
  project$confound <- list(variance = if (length(var_rows)) do.call(rbind, var_rows) else NULL,
                           per_patient = per_patient, site = site, notes = notes)
  project
}
