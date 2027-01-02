test_that("cs_palette orders group tops first, then control tops, and is stable", {
  p <- toy_project("summary")
  pal <- cs_palette(p)
  expect_true(all(c("taxon", "rank", "order", "colour", "source") %in% names(pal)))
  g <- pal[pal$rank == "genus", ]
  tops <- unique(unlist(lapply(p$summary, function(s) s$top$genus[s$top$mean_rel > 0])))
  expect_true(all(g$taxon[seq_along(tops)] %in% tops))
  expect_equal(g$colour[1], .CS_COLOURS[1])
  expect_false(anyDuplicated(g$taxon) > 0)
  coloured <- g$colour[g$colour != .CS_GREY_REST]
  expect_false(anyDuplicated(coloured) > 0)
  expect_identical(cs_palette(p), pal)
})

test_that("pinned colours win and are not reused", {
  p <- toy_project("summary")
  first <- cs_palette(p)$taxon[2]
  p$config$palette <- list(); p$config$palette[[first]] <- "#123456"
  pal <- cs_palette(p)
  expect_equal(pal$colour[pal$taxon == first], "#123456")
  expect_equal(pal$source[pal$taxon == first], "pinned")
  expect_equal(sum(pal$colour == "#123456"), 1)
})

test_that("labels, italic labels and taxon colours", {
  labs <- .cs_labels(list(labels = list(sample = "BAL")))
  expect_equal(labs$sample, "BAL"); expect_equal(labs$controls, "controls")
  expect_equal(.fill_labels("% of {samples} reads in {sample} and {control}", labs), "% of samples reads in BAL and control")
  expect_equal(.cap1("negative controls"), "Negative controls")
  e <- .italic(c("Streptococcus", "Other", "Ralstonia"), bold = "Ralstonia")
  expect_true(is.expression(e))
  expect_equal(vapply(e, function(x) paste(deparse(x), collapse = ""), ""),
               c("italic(\"Streptococcus\")", "\"Other\"", "bolditalic(\"Ralstonia\")"))
  pal <- data.frame(taxon = c("B", "A"), rank = "genus", order = 1:2, colour = c("#000001", "#000002"), source = "auto")
  expect_equal(.taxon_colours(c("A", "Other", "Z", "B"), pal),
               c(B = "#000001", A = "#000002", Z = .CS_COLOURS[1], Other = .CS_OTHER))   # Z borrows a free colour
})

test_that("group colours default in group order and accept overrides", {
  cfg <- list(groups = c("N", "L", "H"), group_colours = list(H = "#abcdef"))
  gc <- .group_colours(cfg)
  expect_equal(names(gc), c("N", "L", "H"))
  expect_equal(unname(gc[1:2]), .CS_GROUP_COLOURS[1:2])
  expect_equal(unname(gc["H"]), "#ABCDEF")
})

test_that("panel chunks, grid, titles and file-safe names", {
  expect_equal(.panel_chunks(letters[1:5]), list(letters[1:4], "e"))
  expect_equal(.panel_grid(1), c(1, 1)); expect_equal(.panel_grid(2), c(1, 2))
  expect_equal(.panel_grid(3), c(2, 2)); expect_equal(.panel_grid(4), c(2, 2))
  cfg <- list(classifications = list(x = list(classifier = "DADA2", reference = "eHOMD"), y = list(classifier = NA, reference = NA)))
  expect_equal(.panel_title(cfg, "x"), "DADA2 + eHOMD")
  expect_equal(.panel_title(cfg, "y"), "y")
  expect_equal(.safe_name("V3/V4"), "V3V4")
  f <- tempfile(fileext = ".png")
  pl <- lapply(1:2, function(i) ggplot2::ggplot(data.frame(x = 1, y = i), ggplot2::aes(.data$x, .data$y)) + ggplot2::geom_point())
  ggplot2::ggsave(f, .assemble(pl, "T", c("E", "F")), width = 4, height = 3, dpi = 72, bg = "white")
  expect_gt(file.size(f), 1000)
})

test_that("the shared legend gets its own row above the panels, and the tags still run over the panels", {
  mk <- function(i) ggplot2::ggplot(data.frame(x = c("a", "b"), y = 1:2, f = c("g1", "g2")),
                                    ggplot2::aes(.data$x, .data$y, fill = .data$f)) + ggplot2::geom_col() +
    ggplot2::ggtitle(paste("panel", i))
  expect_gt(.legend_height_cm(mk(1)), 0)
  no_legend <- ggplot2::ggplot(data.frame(x = 1, y = 1), ggplot2::aes(.data$x, .data$y)) + ggplot2::geom_point()
  expect_equal(.legend_height_cm(no_legend), 0)
  fig <- .assemble(lapply(1:4, mk), "T", LETTERS[1:4])
  expect_s3_class(fig$patches$plots[[1]], "guide_area")              # the legend row comes first
  f <- tempfile(fileext = ".png")
  ggplot2::ggsave(f, fig, width = 6, height = 5, dpi = 72, bg = "white")
  expect_gt(file.size(f), 1000)
  # three panels in a 2 x 2 grid leave one cell empty rather than failing
  ggplot2::ggsave(f, .assemble(lapply(1:3, mk), "T", LETTERS[1:3]), width = 6, height = 5, dpi = 72, bg = "white")
  expect_gt(file.size(f), 1000)
})

test_that("species_unassigned only accepts show or drop", {
  amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
  expect_error(cs_config(fx_config(list(amp), list(species_unassigned = "hide"))), "species_unassigned")
  expect_equal(cs_config(fx_config(list(amp), list(species_unassigned = "drop")))$species_unassigned, "drop")
  expect_equal(cs_config(fx_config(list(amp)))$species_unassigned, "show")
})

test_that("panel titles are unique within a platform; the id is added only for a clash", {
  cl <- function(plat, a, r) list(platform = plat, classifier = a, reference = r)
  cfg <- list(classifications = list(x1 = cl("S", "A", "R1"), x2 = cl("S", "A", "R1"), x3 = cl("S", "B", "R1"),
                                     l1 = cl("L", "A", "R1")))
  expect_equal(.panel_title(cfg, "x1"), "A + R1 (x1)")
  expect_equal(.panel_title(cfg, "x2"), "A + R1 (x2)")
  expect_equal(.panel_title(cfg, "x3"), "B + R1")
  expect_equal(.panel_title(cfg, "l1"), "A + R1")   # same name on another platform is not a clash
})

test_that("positions 21-40 take the second fixed colour set, then one grey", {
  taxa <- sprintf("T%02d", 1:45)
  a <- .assign_colours(taxa, "genus", list())
  expect_equal(a$colour[21:40], .CS_COLOURS_2)
  expect_false(anyDuplicated(a$colour[1:40]) > 0)
  expect_false(any(a$colour[1:40] == .CS_GREY_REST))
  expect_true(all(a$colour[41:45] == .CS_GREY_REST))
  expect_length(.CS_COLOURS_2, 20)
})

test_that("a bold taxon label is drawn differently from a plain italic one", {
  skip_if_not(capabilities("png"))
  drawn <- function(e) {
    f <- withr::local_tempfile(fileext = ".png")
    grDevices::png(f, 400, 100, res = 150)
    grid::grid.newpage(); grid::grid.text(e)
    grDevices::dev.off()
    unname(tools::md5sum(f))
  }
  expect_equal(drawn(.italic("Ralstonia")), drawn(.italic("Ralstonia")))
  expect_false(drawn(.italic("Ralstonia", bold = "Ralstonia")) == drawn(.italic("Ralstonia")))
})
