ctx_for <- function(p, d) list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config),
                              cfg = p$config, all = d)

test_that("01 rarefaction ends at each library's observed genera and depth", {
  p <- toy_project("summary")
  d <- .spec_01()$data(p, "short_A_R1")
  fo <- p$filtered$short_A_R1
  gm <- cs_rank(fo$filt, "genus", fo$analysis_libs)
  expect_setequal(unique(d$sample), fo$analysis_libs)
  last <- d[order(d$sample, -d$depth), ]; last <- last[!duplicated(last$sample), ]
  expect_equal(last$depth, unname(colSums(gm)[last$sample]))
  expect_equal(last$richness, unname(colSums(gm > 0)[last$sample]), tolerance = 1e-9)
  expect_true(all(d$richness[d$depth == 0] == 0))
  b <- ggplot2::ggplot_build(.spec_01()$plot(cbind(classification = "short_A_R1", d), ctx_for(p, d)))
  expect_true(all(unique(b$data[[1]]$colour) %in% .group_colours(p$config)))
})

test_that("02 control composition: shares add to 100 per control, top N plus Other, palette colours", {
  p <- toy_project("summary")
  d <- .spec_02()$data(p, "short_A_R1")
  fo <- p$filtered$short_A_R1
  expect_setequal(unique(d$control), fo$controls)
  s <- tapply(d$pct, d$control, sum)
  expect_true(all(abs(s[s > 0] - 100) < 1e-9))
  expect_lte(length(setdiff(unique(d$genus), "Other")), p$config$top_n)
  expect_equal(unique(d$reads[d$control == fo$controls[1]]), sum(fo$raw$counts[, fo$controls[1]]))
  ctx <- ctx_for(p, d)
  b <- ggplot2::ggplot_build(.spec_02()$plot(d, ctx))
  cols <- .taxon_colours(d$genus, ctx$pal)
  expect_setequal(unique(b$data[[1]]$fill), unique(cols))
  # an expression in ggplot2 3, a list of calls in ggplot2 4
  labs <- as.list(b$plot$scales$get_scales("fill")$get_labels())
  italic <- vapply(labs, function(l) is.call(l) && identical(l[[1]], as.name("italic")), TRUE)
  expect_equal(sum(italic), length(setdiff(unique(d$genus), "Other")))
  cap <- .spec_02()$caption(d, .cs_labels(list(labels = list(controls = "blanks"))))
  expect_match(cap, "^Blanks by type: ")
  expect_match(cap, "PCR")
})

test_that("more than four classifications continue in a _p2 file with tags from E", {
  p <- toy_project("summary")
  cl <- p$config$classifications
  cl$short_X <- utils::modifyList(cl$short_A_R1, list(id = "short_X", classifier = "X"))
  p$config$classifications <- cl[c("short_A_R1", "short_A_R2", "short_B_R1", "short_B_R2", "short_X",
                                   "long_A_R1", "long_A_R2", "long_B_R1", "long_B_R2")]
  p$filtered$short_X <- p$filtered$short_A_R1
  p$summary$short_X <- p$summary$short_A_R1
  d <- tempfile("figs"); dir.create(d)
  idx <- cs_figures(p, dir = d, stage = 1)
  r <- idx[idx$id == "01", ]
  expect_equal(r$file, c("01_rarefaction_Short-read.png", "01_rarefaction_Short-read_p2.png", "01_rarefaction_Long-read.png"))
  dat <- utils::read.csv(file.path(d, r$data_file[2]), stringsAsFactors = FALSE)
  expect_equal(unique(dat$panel), "E")
  expect_equal(unique(dat$classification), "short_X")
})
