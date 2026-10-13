fig_dir <- function() { d <- tempfile("figs"); dir.create(d); d }

test_that("cs_figures writes figure 04 per platform with data, palette and index", {
  p <- toy_project("summary")
  d <- fig_dir()
  idx <- cs_figures(p, dir = d, stage = 1)
  r <- idx[idx$id == "04", ]
  expect_equal(r$status, c("written", "written"))
  expect_equal(r$file, c("04_reads_removed_Short-read.png", "04_reads_removed_Long-read.png"))
  for (f in c(r$file, r$data_file, "palette.csv", "figures.csv")) expect_true(file.exists(file.path(d, f)), info = f)
  dat <- utils::read.csv(file.path(d, r$data_file[1]), stringsAsFactors = FALSE)
  expect_equal(names(dat)[1:3], c("platform", "classification", "panel"))
  expect_setequal(unique(dat$classification), c("short_A_R1", "short_A_R2", "short_B_R1", "short_B_R2"))
  sums <- tapply(dat$pct, dat$classification, sum)
  expect_true(all(abs(sums - 100) < 1e-9))
  st <- p$filtered$short_B_R2$steps
  expect_equal(dat$pct[dat$classification == "short_B_R2"], st$pct)
  expect_true(all(c("id", "stage", "platform", "file", "data_file", "title", "caption", "status", "reason") %in% names(idx)))
  expect_match(r$title[1], "^Short-read: Reads removed by the filter \\(% of samples reads\\)$")
})

test_that("cs_figures needs a folder when the project has no output folder", {
  expect_error(cs_figures(toy_project("summary")), "give 'dir'")
})

test_that("a spec whose condition fails is listed as skipped", {
  sp <- .spec_04(); sp$applies <- function(project) "not applicable here"
  row <- .fig_row(sp, "t", "skipped", "not applicable here")
  expect_equal(row$status, "skipped"); expect_equal(row$reason, "not applicable here")
  expect_true("04" %in% vapply(.cs_figure_specs(), `[[`, "", "id"))
})

test_that("panel figures draw every legend key so patchwork collects one shared legend", {
  # ggplot2 >= 3.5 leaves keys blank for values absent from a panel unless show.legend = TRUE;
  # the panels' legends then differ and patchwork shows one legend per panel
  p <- toy_project("summary")
  ctx <- list(pal = cs_palette(p), groups = .group_colours(p$config), labs = .cs_labels(p$config), cfg = p$config)
  for (sp in .cs_figure_specs()) {
    if (isTRUE(sp$single_panel) || sp$id == "07") next
    x <- sp$data(p, "short_A_R1")
    x <- cbind(platform = "Short-read", classification = "short_A_R1", panel = "A", x)
    pl <- sp$plot(x, c(ctx, list(all = x)))
    expect_true(isTRUE(pl$layers[[1]]$show.legend), info = sp$id)
  }
})
