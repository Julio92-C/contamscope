.spec_01 <- function() list(
  id = "01", name = "rarefaction", stage = 1,
  title = "Rarefaction of {sample} libraries",
  caption = "Expected number of genera against reads, one line per {sample} library in the analysis, coloured by group.",
  empty_reason = "no data (or relative abundances only, which cannot be rarefied) for",
  data = function(project, id) {
    fo <- project$filtered[[id]]; a <- fo$analysis_libs; s <- project$samples
    if (identical(attr(fo$raw_all, "units"), "relative")) return(data.frame())
    gm <- cs_rank(fo$filt, "genus", a)
    if (!nrow(gm)) return(data.frame())
    out <- lapply(a, function(l) {
      x <- round(gm[, l]); n <- sum(x)
      steps <- unique(round(seq(0, n, length.out = 21)))
      steps <- steps[steps > 0]
      r <- if (length(steps)) as.numeric(suppressWarnings(vegan::rarefy(x, sample = steps))) else numeric(0)
      data.frame(sample = l, group = as.character(s$group[match(l, s$sample_code)]), depth = c(0, steps),
                 richness = c(0, r), stringsAsFactors = FALSE)
    })
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    ggplot2::ggplot(d, ggplot2::aes(.data$depth, .data$richness, group = .data$sample, colour = .data$group)) +
      ggplot2::geom_line(alpha = 0.7, show.legend = TRUE) +
      ggplot2::scale_colour_manual(values = ctx$groups, limits = ctx$cfg$groups, name = NULL, drop = FALSE) +
      ggplot2::guides(colour = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::labs(x = "Reads", y = "Genera") + .theme_cs()
  })
