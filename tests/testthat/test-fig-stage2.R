ctx_for <- function(p, d) list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config),
                               cfg = p$config, all = d, legend_ncol = 3)

test_that("08 equals the engine's beneath-the-dominant table; enriched genera are bold", {
  p <- toy_project("summary")
  b <- p$summary$short_A_R1$beneath; b <- b[b$mean_rel > 0, ]
  d <- .spec_08()$data(p, "short_A_R1")
  expect_equal(d$genus, b$genus); expect_equal(d$pct, 100 * b$mean_rel); expect_equal(d$enriched, b$sample_enriched)
  expect_equal(range(d$rank), c(p$config$top_n + 1, max(b$rank)))
  cap <- .fig_caption(.spec_08(), d, .cs_labels(p$config), p$config)
  expect_match(cap, sprintf("ranked %d to %d", min(d$rank), max(d$rank)))
  expect_match(cap, paste0(p$config$enrichment_fold, "x"))
  d$enriched[which(d$pct > 0)[1]] <- TRUE
  bl <- ggplot2::ggplot_build(.spec_08()$plot(d, ctx_for(p, d)))
  yl <- vapply(bl$layout$panel_scales_y[[1]]$get_labels(), function(x) paste(deparse(x), collapse = ""), "")
  expect_true(any(grepl("^bold\\(italic", yl)))
})

test_that("09 counts equal the engine's group intersections", {
  p <- toy_project("summary")
  it <- p$summary$short_A_R1$intersections; G <- p$config$groups
  d <- .spec_09()$data(p, "short_A_R1")
  u <- unique(d[, c("intersection", "genera")])
  expect_equal(u$genera, it$genera[match(u$intersection, it$groups)])
  expect_equal(nrow(d), nrow(u) * length(G))
  for (k in u$intersection) expect_setequal(d$group[d$intersection == k & d$member], strsplit(k, " & ", fixed = TRUE)[[1]])
  expect_no_error(ggplot2::ggplot_build(.spec_09()$plot(d, ctx_for(p, d))))
})

test_that("10 shows the top genera of every comparison set, Other completing 100%", {
  p <- toy_project("summary")
  cg <- p$summary$short_A_R1$comparison_genus
  d <- .spec_10()$data(p, "short_A_R1")
  expect_setequal(unique(d$set), unique(cg$set))
  s <- tapply(d$pct, d$set, sum); expect_true(all(abs(s - 100) < 1e-9))
  top <- d[d$genus != "Other", ]
  expect_true(all(tapply(top$rank, top$set, max) <= p$config$top_n))
  k <- match(paste(top$set, top$genus), paste(cg$set, cg$genus))
  expect_equal(top$pct, 100 * cg$mean_rel[k])
  p2 <- p; p2$config$comparisons <- list()
  expect_match(.spec_10()$applies(p2), "no comparisons")
})

test_that("11 is skipped without a species rank; with species, it averages within-genus shares per library", {
  p <- toy_project("summary")
  expect_match(.spec_11()$applies(p), "no species")
  fo <- p$filtered$long_A_R1; li <- fo$filt$lineage; cn <- fo$filt$counts
  # split every genus into 7 species rows with unequal reads, plus one row without a species
  k <- rep(seq_len(nrow(cn)), each = 8)
  w <- c(0.30, 0.20, 0.15, 0.12, 0.10, 0.06, 0.04, 0.03)
  fo$filt$counts <- round(cn[k, , drop = FALSE] * rep(w, nrow(cn)))
  rownames(fo$filt$counts) <- paste0("f", seq_along(k))
  li2 <- li[k, ]; rownames(li2) <- rownames(fo$filt$counts)
  li2$species <- ifelse(rep(1:8, nrow(cn)) == 8, NA, paste(li2$genus, letters[rep(1:8, nrow(cn))]))
  fo$filt$lineage <- li2; p$filtered$long_A_R1 <- fo
  expect_null(.spec_11()$applies(p))
  d <- .spec_11()$data(p, "long_A_R1")
  expect_lte(length(unique(d$genus)), 4)
  s <- tapply(d$pct, paste(d$genus, d$group), sum); expect_true(all(abs(s - 100) < 1e-9))
  expect_true(all(c("Other", "unassigned") %in% d$species))
  expect_true(all(tapply(d$species, paste(d$genus, d$group), function(x) length(setdiff(x, c("Other", "unassigned")))) <= 5))
  # independent recomputation for one genus and group
  sm <- p$summary$long_A_R1; gn <- d$genus[1]; g <- d$group[1]
  l <- sm$libs[sm$grp == g]
  m <- rowsum(fo$filt$counts[li2$genus %in% gn, l, drop = FALSE], ifelse(is.na(li2$species[li2$genus %in% gn]), "unassigned", li2$species[li2$genus %in% gn]))
  m <- m[, colSums(m) > 0, drop = FALSE]
  top <- names(sort(rowMeans(sweep(m, 2, colSums(m), "/"))[setdiff(rownames(m), "unassigned")], decreasing = TRUE))[1]
  expect_equal(d$pct[d$genus == gn & d$group == g & d$species == top], 100 * mean(m[top, ] / colSums(m)))
  expect_equal(nrow(.spec_11()$data(p, "short_A_R1")), 0)
  pal <- cs_palette(p)
  ctx <- ctx_for(p, d); ctx$pal <- pal
  ld <- ggplot2::ggplot_build(.spec_11()$plot(d, ctx))$data[[1]]
  expect_true(pal$colour[pal$rank == "species" & pal$taxon == top] %in% ld$fill)
})

test_that("12 is one project figure built from cs_robust's cross-platform table", {
  p <- toy_project("robust")
  expect_null(.spec_12()$applies(p))
  expect_match(.spec_12()$applies(toy_project("summary")), "cs_robust")
  cr <- p$robust$cross
  d <- .spec_12()$data(p)
  b <- d[d$panel == "B", ]
  expect_equal(b$value[b$measure == "same library"], cr$bray_curtis_paired)
  expect_equal(b$value[b$measure == "different libraries"], cr$bray_curtis_unpaired)
  expect_equal(unique(d$rho[d$panel == "A"]), cr$spearman_rho[match(unique(d$classification[d$panel == "A"]), cr$classification)])
  # the second platform's first classification missing from cs_robust's table: panel A uses the next one
  p3 <- p; p3$robust$cross <- cr[cr$classification != "long_A_R1", ]
  d3 <- .spec_12()$data(p3)
  expect_equal(unique(d3$classification[d3$panel == "A"]), "long_A_R2")
  f <- tempfile("f12"); dir.create(f)
  expect_no_error(.draw_project(.spec_12(), p3, "t", f, list(pal = cs_palette(p3), groups = .group_colours(p3$config),
                                                               labs = .cs_labels(p3$config), cfg = p3$config)))
  a <- d[d$panel == "A", ]
  sm <- p$summary; libs <- intersect(sm[[a$reference[1]]]$libs, sm[[a$classification[1]]]$libs)
  g <- a$genus[1]
  expect_equal(a$x[1], 100 * mean(sm[[a$reference[1]]]$rel[g, libs]))
  p1 <- p; p1$config$classifications <- p1$config$classifications[1:4]; p1$summary <- p1$summary[1:4]
  expect_match(.spec_12()$applies(p1), "two platforms")
})

test_that("13 pairs references of the same classifier; both + this-only = 100 per group", {
  p <- toy_project("summary")
  expect_equal(.reference_partner(p$config, "short_A_R1"), "short_A_R2")
  expect_equal(.reference_partner(p$config, "long_B_R2"), "long_B_R1")
  d <- .spec_13()$data(p, "short_A_R2")
  s <- tapply(d$pct, d$group, sum); expect_true(all(abs(s - 100) < 1e-9))
  # remove one genus from the partner in the first library only: only that library's "both" share drops
  q <- p; raw <- q$filtered$short_A_R1$raw; sm <- q$summary$short_A_R2
  k <- sm$libs[1]; g <- sm$grp[1]; gn <- names(which.max(sm$rel[, k]))
  raw$counts[raw$lineage$genus %in% gn, k] <- 0
  q$filtered$short_A_R1$raw <- raw
  d2 <- .spec_13()$data(q, "short_A_R2")
  drop <- d$pct[d$group == g & d$category == "both"] - d2$pct[d2$group == g & d2$category == "both"]
  expect_equal(drop, 100 * sm$rel[gn, k] / sum(sm$grp == g))
  other <- setdiff(unique(d$group), g)
  expect_equal(d2$pct[d2$group %in% other], d$pct[d$group %in% other])
  p1 <- p
  for (i in names(p1$config$classifications)) p1$config$classifications[[i]]$reference <- "R1"
  expect_match(.spec_13()$applies(p1), "two references")
})

test_that("cs_figures stage 2 writes every applicable figure and uses the configured words", {
  p <- toy_project("robust")
  p$config$labels <- list(sample = "BAL", samples = "BAL libraries", control = "blank", controls = "blanks")
  d <- tempfile("figs"); dir.create(d)
  idx <- cs_figures(p, dir = d, stage = 2, verify = FALSE)
  expect_setequal(unique(idx$id), c("08", "09", "10", "11", "12", "13", "14", "15"))
  # 11 and 14 need a species rank, which the toy has none of; 15 needs cs_confound, which has not run
  expect_equal(idx$status[idx$id == "11"], "skipped")
  expect_equal(idx$status[idx$id == "14"], "skipped")
  expect_equal(idx$status[idx$id == "15"], "skipped")
  expect_match(idx$reason[idx$id == "15"], "cs_confound")
  w <- idx[idx$status == "written", ]
  expect_equal(nrow(w), 9)
  expect_true("12_cross_platform.png" %in% w$file)
  for (f in c(w$file, w$data_file)) expect_true(file.size(file.path(d, f)) > 0, info = f)
  expect_false(any(grepl("tissue|control", c(idx$title, idx$caption), ignore.case = TRUE)))
  expect_true(all(grepl("BAL", w$title)))
  pal <- cs_palette(p); d10 <- .spec_10()$data(p, "short_A_R1")
  ld <- ggplot2::ggplot_build(.spec_10()$plot(d10, ctx_for(p, d10)))$data[[1]]
  g1 <- setdiff(d10$genus, "Other")[1]
  expect_true(pal$colour[pal$rank == "genus" & pal$taxon == g1] %in% ld$fill)
})

test_that("the variance figure draws one bar per screened variable and names its design", {
  p <- toy_project("confound")
  sp <- .spec_15()
  expect_null(sp$applies(p))
  d <- sp$data(p, "short_A_R1")
  v <- p$confound$variance
  v <- v[v$classification == "short_A_R1", ]
  expect_setequal(d$variable, v$variable)
  expect_equal(d$r2[match(v$variable, d$variable)], 100 * v$r2, tolerance = 1e-8)
  expect_equal(d$p[match(v$variable, d$variable)], v$p)
  expect_true(all(d$design %in% c("within", "between", "unrestricted")))
  expect_s3_class(sp$plot(d, list(cfg = p$config, pal = cs_palette(p), all = d, legend_ncol = 1)), "ggplot")
  # the caption must say the bars do not partition the variance, or a reader will add them up
  expect_match(.fig_caption(sp, d, .cs_labels(p$config), p$config), "do not partition")
  # and it must be skipped, not drawn empty, when the screen has not run
  q <- toy_project("summary")
  expect_match(sp$applies(q), "cs_confound")
})

test_that("the species figure is per group, patient-weighted, and sums to 100% per group", {
  amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
  p <- cs_summary(cs_decontam(cs_filter(cs_read(fx_config(list(amp))))))
  skip_if_not(.has_species(p), "the amplicon fixture has no species rank")
  sp <- .spec_14()
  expect_null(sp$applies(p))
  d <- sp$data(p, "amp")
  skip_if(!NROW(d), "no species rows in the fixture")
  expect_true(all(c("group", "species", "patients", "pct") %in% names(d)))
  for (g in unique(d$group)) expect_equal(sum(d$pct[d$group == g]), 100, tolerance = 1e-6, info = g)
  # one column per patient, not per library
  smi <- p$summary$amp
  for (g in unique(d$group)) {
    l <- smi$libs[smi$grp %in% g]
    pat <- p$samples$patient[match(l, p$samples$sample_code)]
    expect_equal(unique(d$patients[d$group == g]), length(unique(.pat_key(l, pat))), info = g)
  }
  # reads the classifier could not place must stay visible as unassigned, never folded into Other
  expect_false(any(d$species == .CS_OTHER_NAME & d$pct == 0))
  expect_s3_class(sp$plot(d, list(cfg = p$config, pal = cs_palette(p), all = d, legend_ncol = 1)), "ggplot")
})

test_that("species_unassigned: drop leaves out reads above species rank and still sums to 100% per group", {
  amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
  p <- cs_summary(cs_decontam(cs_filter(cs_read(fx_config(list(amp))))))
  skip_if_not(.has_species(p), "the amplicon fixture has no species rank")
  shown <- .spec_14()$data(p, "amp")
  skip_if_not(any(shown$species == "unassigned"), "no unassigned reads in the fixture")
  p$config$species_unassigned <- "drop"
  d <- .spec_14()$data(p, "amp")
  expect_false(any(d$species == "unassigned"))
  for (g in unique(d$group)) expect_equal(sum(d$pct[d$group == g]), 100, tolerance = 1e-6, info = g)
  expect_match(.spec_14()$caption(d, list(sample = "sample"), p$config), "not counted")
  # a library whose reads are all above species rank is left out, not averaged in as zero
  fo <- p$filtered$amp; li <- fo$filt$lineage; lib1 <- p$summary$amp$libs[1]
  fo$filt$counts[!is.na(li$species), lib1] <- 0
  p$filtered$amp <- fo
  d0 <- .spec_14()$data(p, "amp")
  for (g in unique(d0$group)) expect_equal(sum(d0$pct[d0$group == g]), 100, tolerance = 1e-6, info = g)
  d11 <- .spec_11()$data(p, "amp")
  expect_false(any(d11$species == "unassigned"))
})
