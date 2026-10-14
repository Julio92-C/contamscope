test_that("05 equals the engine's top genera and Other completes 100% per group", {
  p <- toy_project("summary")
  sm <- p$summary$short_A_R1
  d <- .spec_05()$data(p, "short_A_R1")
  top <- d[d$genus != "Other", ]
  k <- match(paste(top$group, top$genus), paste(sm$top$group, sm$top$genus))
  expect_false(anyNA(k))
  expect_equal(top$pct, 100 * sm$top$mean_rel[k])
  s <- tapply(d$pct, d$group, sum)
  expect_true(all(abs(s - 100) < 1e-9))
  bg <- sm$by_group; g <- "High"
  rest <- bg[bg$group == g & !bg$genus %in% top$genus[top$group == g], ]
  expect_equal(d$pct[d$group == g & d$genus == "Other"], 100 * sum(rest$mean_rel), tolerance = 1e-9)
})

test_that("05 colours come from the project palette on every platform", {
  p <- toy_project("summary"); pal <- cs_palette(p)
  for (id in c("short_A_R1", "long_A_R1")) {
    d <- cbind(classification = id, .spec_05()$data(p, id))
    ctx <- list(pal = pal, groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config, all = d)
    b <- ggplot2::ggplot_build(.spec_05()$plot(d, ctx))
    ld <- b$data[[1]]
    g <- setdiff(unique(d$genus), "Other")[1]
    expect_true(pal$colour[match(g, pal$taxon)] %in% ld$fill)
  }
})

test_that("06 stream: one column per analysis library, ordered by group, shares add to 100", {
  p <- toy_project("summary")
  sm <- p$summary$short_A_R1
  d <- .spec_06()$data(p, "short_A_R1")
  expect_setequal(unique(d$sample), sm$libs)
  expect_setequal(setdiff(unique(d$genus), "Other"), unique(sm$top$genus[sm$top$mean_rel > 0]))
  s <- tapply(d$pct, d$sample, sum)
  expect_true(all(abs(s - 100) < 1e-9))
  pos <- unique(d[, c("sample", "group", "position")])
  pos <- pos[order(pos$position), ]
  expect_equal(pos$position, seq_len(nrow(pos)))
  expect_false(is.unsorted(match(pos$group, p$config$groups)))
  ctx <- list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config,
              all = cbind(classification = "short_A_R1", d))
  expect_s3_class(.spec_06()$plot(ctx$all, ctx), "ggplot")
  expect_no_error(ggplot2::ggplot_build(.spec_06()$plot(ctx$all, ctx)))
})
