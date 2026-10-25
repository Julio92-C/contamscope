test_that("03 lists genera found in the controls with prevalence and share for both sets", {
  p <- toy_project("summary")
  d <- .spec_03()$data(p, "short_A_R1")
  fo <- p$filtered$short_A_R1
  tab <- fo$decontam_input$table
  gm <- cs_rank(tab, "genus", c(fo$sample_libs, fo$controls))
  in_c <- rownames(gm)[rowSums(gm[, fo$controls, drop = FALSE] > 0) > 0]
  expect_true(all(d$genus %in% in_c))
  expect_lte(length(unique(d$genus)), 25)
  expect_equal(nrow(d), 4 * length(unique(d$genus)))
  g <- d$genus[1]
  pc <- d$value[d$genus == g & d$set == "control" & d$measure == "prevalence"]
  expect_equal(pc, 100 * mean(gm[g, fo$controls] > 0))
  ps <- d$value[d$genus == g & d$set == "sample" & d$measure == "prevalence"]
  expect_equal(ps, 100 * mean(gm[g, fo$sample_libs] > 0))
  fl <- fo$flags; hit <- as.character(fl$taxon[fl$contaminant & fl$level == "genus"])
  expect_equal(unique(d$genus[d$flagged]), intersect(unique(d$genus), hit))
  expect_true(all(d$value >= 0 & d$value <= 100))
})

test_that("03 plot uses the configured words and marks flagged genera bold", {
  p <- toy_project("summary")
  p$config$labels <- list(sample = "BAL", samples = "BAL libraries", control = "blank", controls = "blanks")
  d <- cbind(classification = "short_A_R1", .spec_03()$data(p, "short_A_R1"))
  d$flagged[1:4] <- TRUE
  ctx <- list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config, all = d)
  b <- ggplot2::ggplot_build(.spec_03()$plot(d, ctx))
  fl <- as.character(b$plot$scales$get_scales("fill")$get_labels())
  expect_equal(fl, c("Blanks", "BAL libraries"))
  yl <- vapply(b$layout$panel_scales_y[[1]]$get_labels(), function(x) paste(deparse(x), collapse = ""), "")
  expect_true(any(grepl("^bold\\(italic", yl)))
})
