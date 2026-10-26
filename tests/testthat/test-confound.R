test_that("the paired contrast counts patients on both sides and never invents a verdict", {
  pd <- toy_project("confound")$confound$paired
  skip_if(is.null(pd), "no toy patient has libraries in both a group and the reference group")
  expect_true(all(c("patients_paired", "patients_higher", "patients_lower", "patients_tied",
                    "patients_meeting_fold", "p_sign", "direction_consistent", "reference") %in% names(pd)))
  # the reference side is the first configured group, never the statement's own group
  expect_true(all(pd$reference != pd$group))
  # higher + lower + tied must account for every paired patient, or one has been dropped silently
  expect_equal(pd$patients_higher + pd$patients_lower + pd$patients_tied, pd$patients_paired)
  expect_true(all(pd$patients_meeting_fold <= pd$patients_paired))
  expect_true(all(pd$patients_paired > 0))
  expect_equal(pd$direction_consistent, pd$patients_higher > pd$patients_lower)
  expect_true(all(is.na(pd$p_sign) | (pd$p_sign >= 0 & pd$p_sign <= 1)))
  ps <- toy_project("confound")$confound$paired_similarity
  if (!is.null(ps)) {
    expect_true(all(ps$patients_paired >= 3))
    # Bray-Curtis is bounded; an unbounded value means the profiles were not relative abundances
    for (k in c("median_within_patient", "median_between_patient"))
      expect_true(all(is.na(ps[[k]]) | (ps[[k]] >= 0 & ps[[k]] <= 1)), info = k)
  }
})

test_that("planted truth (c): the one-patient Haemophilus signal never becomes a statement", {
  p <- toy_project("confound")
  pp <- p$confound$per_patient
  # P01 gave 8 of High's 24 libraries and is the only patient over the load cut, so counting
  # libraries makes a third of the group look affected. Counting patients makes it 1 of 17, under the
  # floor, and no statement is generated - so there is no per-patient row to catch either.
  expect_equal(nrow(pp[pp$type == "subset" & pp$genus == "Haemophilus", ]), 0)
  smi <- p$summary$short_A_R1
  hi <- smi$libs[smi$grp == "High"]
  expect_gte(mean(smi$rel["Haemophilus", hi] > p$config$high_load), 0.1)
  bg <- smi$by_group
  expect_lt(bg$high_load_share[bg$group == "High" & bg$genus == "Haemophilus"], 0.1)
})

test_that("planted truth (d): the B4 Escherichia signal is batch-concentrated, not patient-clustered", {
  pp <- toy_project("confound")$confound$per_patient
  e <- pp[pp$type == "subset" & pp$genus == "Escherichia" & pp$classification == "short_A_R1", ]
  expect_true(e$batch_concentrated)
  expect_equal(e$top_batch, "B4")
  expect_false(e$patient_clustered)
})

test_that("variance explained and the site gradient are reported", {
  cf <- toy_project("confound")$confound
  v <- cf$variance[cf$variance$classification == "short_A_R1", ]
  expect_true(all(c("group", "batch", "patient", "sex", "smoking") %in% v$variable))
  expect_true(all(v$r2 >= 0 & v$r2 <= 1))
  expect_true(all(c("proximal_mean", "distal_mean", "p") %in% names(cf$site)))
})

test_that("the variance screen permutes inside patients, or over them, or not at all", {
  p <- toy_project("confound")
  v <- p$confound$variance[p$confound$variance$classification == "short_A_R1", ]
  sch <- stats::setNames(v$permutation, v$variable)
  # sample type and batch change inside a patient, so they are permuted within each one: that is the
  # paired test, and the only one a repeated-sampling cohort licenses
  expect_equal(unname(sch[c("group", "batch")]), c("within patient", "within patient"))
  # sex and smoking are properties of the person, so no permutation inside a patient can change them;
  # the patient becomes the observation and n drops to the patient count
  expect_equal(unname(sch[c("sex", "smoking")]), c("patient means", "patient means"))
  expect_equal(unique(v$n[v$variable %in% c("sex", "smoking")]), unique(v$patients))
  expect_true(all(v$n[v$permutation == "within patient"] > v$patients[v$permutation == "within patient"]))
  # patient identity is the thing being tested, so restricting by it would test nothing
  expect_equal(unname(sch["patient"]), "unrestricted")
  expect_true(all(v$p >= 0 & v$p <= 1))
})

test_that("site arms only include libraries with a known site", {
  p <- toy_project("robust")
  prox <- unlist(p$config$site$proximal)
  hi <- p$summary[[1]]$libs[p$summary[[1]]$grp %in% "High"]
  hi_prox <- hi[p$samples$site[match(hi, p$samples$sample_code)] %in% prox]
  p$samples$site[p$samples$sample_code %in% head(hi_prox, 2)] <- NA
  cf <- cs_confound(p, permutations = 9)$confound
  id <- names(p$summary)[1]
  r <- cf$site[cf$site$classification == id & cf$site$group == "High", ]
  smi <- p$summary[[id]]
  known <- sum(!is.na(p$samples$site[match(smi$libs[smi$grp %in% "High"], p$samples$sample_code)]))
  expect_equal(r$proximal_n + r$distal_n, known)
})

test_that("top patient/batch shares use only libraries with a known patient/batch", {
  p0 <- toy_project("robust"); id <- "short_A_R1"; gn <- "Escherichia"
  expected <- function(p, key) {
    smi <- p$summary[[id]]; ing <- smi$grp %in% "High"
    x <- smi$rel[gn, ][ing]; lib <- smi$libs[ing]
    sig <- ifelse(x > p$config$high_load, x, 0)
    k <- p$samples[[key]][match(lib, p$samples$sample_code)]
    ok <- !is.na(k)
    tot <- tapply(sig[ok], k[ok], sum); top <- names(which.max(tot))
    list(top = top, signal = unname(max(tot) / sum(sig[ok])), lib = mean(k[ok] == top),
         naive = unname(max(tot) / sum(sig)))
  }
  get <- function(p) {
    pp <- cs_confound(p, permutations = 9)$confound$per_patient
    pp[pp$type == "subset" & pp$genus == gn & pp$classification == id, ]
  }
  # the signal libraries of planted truth (d): B4, several patients
  smi0 <- p0$summary[[id]]
  sig_libs <- smi0$libs[smi0$grp %in% "High" & smi0$rel[gn, ] > p0$config$high_load]
  expect_gt(length(sig_libs), 3)
  # patient: two signal libraries lose their patient, so they must leave the denominator too
  p <- p0; p$samples$patient[p$samples$sample_code %in% sig_libs[1:2]] <- NA
  e <- expected(p, "patient"); h <- get(p)
  expect_lt(e$signal, 1 + 1e-12)
  expect_gt(abs(e$naive - e$signal), 0.05)          # the pre-fix denominator would differ
  expect_equal(h$top_patient, e$top)
  expect_equal(h$top_patient_share, e$signal, tolerance = 1e-9)
  # batch: the same two libraries lose their batch instead
  p <- p0; p$samples$batch[p$samples$sample_code %in% sig_libs[1:2]] <- NA
  e <- expected(p, "batch"); h <- get(p)
  expect_gt(abs(e$naive - e$signal), 0.05)
  expect_equal(h$top_batch, e$top)
  expect_equal(h$top_batch_signal_share, e$signal, tolerance = 1e-9)
  expect_equal(h$top_batch_library_share, e$lib, tolerance = 1e-9)
})

test_that("a variable with one library per level does not abort the variance screen", {
  p <- toy_project("robust")
  p$samples$libid <- p$samples$sample_code
  p$config$variables <- c(unlist(p$config$variables), "libid")
  expect_no_warning(res <- cs_confound(p, permutations = 9))
  cf <- res$confound
  expect_true(any(grepl("libid", cf$notes)) || "libid" %in% cf$variance$variable)
})

screen_project <- function() {
  p <- toy_project("robust")
  p$samples$libid <- p$samples$sample_code
  p$config$variables <- c(unlist(p$config$variables), "libid")
  p
}

test_that("a failing adonis2 skips exactly that variable and notes it", {
  p <- screen_project(); real <- vegan::adonis2
  target <- sort(unique(p$samples$batch))
  testthat::local_mocked_bindings(
    adonis2 = function(formula, data, ...) {
      if (identical(levels(data$x), target)) stop("forced failure")
      cl <- as.call(c(list(quote(real_adonis2)), as.list(sys.call())[-1])); e <- new.env(parent = parent.frame()); e$real_adonis2 <- real; eval(cl, e)   # keep lazy LHS evaluating in the caller
    }, .package = "vegan")
  expect_no_warning(res <- cs_confound(p, permutations = 9))
  cf <- res$confound
  for (id in names(p$summary)) {
    v <- cf$variance$variable[cf$variance$classification == id]
    expect_false("batch" %in% v)
    expect_true(all(c("group", "patient", "sex", "smoking") %in% v))
  }
  expect_true(any(grepl("short_A_R1", cf$notes) & grepl("batch", cf$notes) & grepl("forced failure", cf$notes)))
})

test_that("a non-finite R2 or p from adonis2 is skipped with a note", {
  p <- screen_project(); real <- vegan::adonis2
  target <- sort(unique(p$samples$batch))
  testthat::local_mocked_bindings(
    adonis2 = function(formula, data, ...) {
      cl <- as.call(c(list(quote(real_adonis2)), as.list(sys.call())[-1])); e <- new.env(parent = parent.frame()); e$real_adonis2 <- real; fit <- eval(cl, e)   # keep lazy LHS evaluating in the caller
      if (identical(levels(data$x), target)) fit$R2[1] <- NaN
      fit
    }, .package = "vegan")
  expect_no_warning(res <- cs_confound(p, permutations = 9))
  cf <- res$confound
  expect_false("batch" %in% cf$variance$variable)
  expect_true("group" %in% cf$variance$variable)
  expect_true(any(grepl("short_A_R1", cf$notes) & grepl("batch", cf$notes) & grepl("non-finite", cf$notes)))
  expect_true(all(is.finite(cf$variance$r2) & is.finite(cf$variance$p)))
})
