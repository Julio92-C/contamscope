ctx_for <- function(p, d) list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config),
                               cfg = p$config, all = d, legend_ncol = 3)

test_that("08 equals the engine's beneath-the-dominant table; enriched genera are bold", {
  p <- toy_project("summary")
  b <- p$summary$short_A_R1$beneath
  d <- .spec_08()$data(p, "short_A_R1")
  expect_equal(d$genus, b$genus); expect_equal(d$pct, 100 * b$mean_rel); expect_equal(d$enriched, b$tissue_enriched)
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

test_that("11 is skipped without a species rank; with species, shares within each genus add to 100", {
  p <- toy_project("summary")
  expect_match(.spec_11()$applies(p), "no species")
  li <- p$filtered$long_A_R1$filt$lineage
  li$species <- ifelse(seq_len(nrow(li)) %% 2 == 0, paste(li$genus, "alpha"), NA)
  p$filtered$long_A_R1$filt$lineage <- li
  expect_null(.spec_11()$applies(p))
  d <- .spec_11()$data(p, "long_A_R1")
  expect_gt(nrow(d), 0)
  expect_lte(length(unique(d$genus)), 4)
  s <- tapply(d$pct, paste(d$genus, d$group), sum); expect_true(all(abs(s - 100) < 1e-9))
  expect_equal(nrow(.spec_11()$data(p, "short_A_R1")), 0)
  expect_no_error(ggplot2::ggplot_build(.spec_11()$plot(d, ctx_for(p, d))))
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
  sm <- p$summary$short_A_R2; o <- p$summary$short_A_R1
  found <- rownames(o$rel); g <- p$config$groups[1]
  manual <- 100 * mean(colSums(sm$rel[rownames(sm$rel) %in% found, sm$grp == g, drop = FALSE]))
  expect_equal(d$pct[d$group == g & d$category == "both"], manual)
  p1 <- p
  for (i in names(p1$config$classifications)) p1$config$classifications[[i]]$reference <- "R1"
  expect_match(.spec_13()$applies(p1), "two references")
})

test_that("cs_figures stage 2 writes every applicable figure and uses the configured words", {
  p <- toy_project("robust")
  p$config$labels <- list(sample = "BAL", samples = "BAL libraries", control = "blank", controls = "blanks")
  d <- tempfile("figs"); dir.create(d)
  idx <- cs_figures(p, dir = d, stage = 2, verify = FALSE)
  expect_setequal(unique(idx$id), c("08", "09", "10", "11", "12", "13"))
  expect_equal(idx$status[idx$id == "11"], "skipped")
  w <- idx[idx$status == "written", ]
  expect_equal(nrow(w), 9)
  expect_true("12_cross_platform.png" %in% w$file)
  for (f in c(w$file, w$data_file)) expect_true(file.size(file.path(d, f)) > 0, info = f)
  expect_false(any(grepl("tissue|control", c(idx$title, idx$caption), ignore.case = TRUE)))
  expect_true(all(grepl("BAL", w$title)))
})
