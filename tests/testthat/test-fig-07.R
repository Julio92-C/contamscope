test_that("07 core heatmap equals the engine's core and group means", {
  p <- toy_project("summary")
  sm <- p$summary$short_A_R1
  d <- .spec_07()$data(p, "short_A_R1")
  expect_equal(unique(d$genus), utils::head(sm$core$genus, 50))
  expect_equal(nrow(d), length(unique(d$genus)) * length(p$config$groups))
  bg <- sm$by_group
  k <- match(paste(d$genus, d$group), paste(bg$genus, bg$group))
  expect_equal(d$pct, 100 * bg$mean_rel[k])
  ctx <- list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config,
              all = cbind(classification = "short_A_R1", d))
  b <- ggplot2::ggplot_build(.spec_07()$plot(ctx$all, ctx))
  yl <- vapply(b$plot$scales$get_scales("y")$get_labels(), function(x) paste(deparse(x), collapse = ""), "")
  expect_true(all(grepl("^italic", yl)))
})

test_that("07 gives no data when the core is empty", {
  p <- toy_project("summary")
  p$summary$short_A_R1$core <- p$summary$short_A_R1$core[0, ]
  expect_equal(nrow(.spec_07()$data(p, "short_A_R1")), 0)
})

test_that("stage-1 figures use the configured words, never 'tissue' or 'control'", {
  p <- toy_project("summary")
  p$config$labels <- list(sample = "BAL", samples = "BAL libraries", control = "blank", controls = "blanks")
  d <- tempfile("figs"); dir.create(d)
  idx <- cs_figures(p, dir = d, stage = 1)
  expect_setequal(unique(idx$id), c("01", "02", "03", "04", "05", "06", "07"))
  expect_true(all(idx$status == "written"))
  texts <- c(idx$title, idx$caption)
  ctx <- list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config)
  for (sp in .cs_figure_specs()) {
    if (isTRUE(sp$project_level)) next
    x <- sp$data(p, "short_A_R1")
    if (!nrow(x)) next
    x <- cbind(platform = "Short-read", classification = "short_A_R1", panel = "A", x)
    pl <- sp$plot(x, c(ctx, list(all = x)))
    b <- ggplot2::ggplot_build(pl)
    texts <- c(texts, unlist(pl$labels),
               unlist(lapply(c(b$plot$scales$scales, b$layout$panel_scales_x, b$layout$panel_scales_y),
                             function(s) tryCatch(as.character(s$get_labels()), error = function(e) character(0)))))
  }
  expect_false(any(grepl("tissue|control", texts, ignore.case = TRUE)), info = paste(grep("tissue|control", texts, value = TRUE, ignore.case = TRUE), collapse = " | "))
  expect_true(any(grepl("BAL", texts)))
})
