.spec_08 <- function() list(
  id = "08", name = "beneath_dominant", stage = 2, height = 1.3,
  title = "Beneath the dominant genera ({sample} libraries)",
  caption = function(d, labs, cfg) paste0("Genera ranked ", min(d$rank), " to ", max(d$rank), " by mean relative abundance ",
                                          "in each group of ", labs$sample, " libraries; bubble size and colour: mean %. ",
                                          "Bold: at least ", cfg$enrichment_fold, "x more abundant in ", labs$sample,
                                          " libraries than in the ", labs$controls, "."),
  data = function(project, id) {
    b <- project$summary[[id]]$beneath
    if (is.null(b) || !nrow(b)) return(data.frame())
    b <- b[b$mean_rel > 0, , drop = FALSE]
    if (!nrow(b)) return(data.frame())
    data.frame(group = b$group, rank = b$rank, genus = b$genus, pct = 100 * b$mean_rel, control_pct = 100 * b$control_mean,
               enriched = b$tissue_enriched, stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    pos <- ctx$all$pct[ctx$all$pct > 0]
    rng <- if (length(pos)) range(log10(pos)) else c(-3, 2)
    bold <- unique(d$genus[d$enriched])
    o <- stats::aggregate(rank ~ genus, d, min)
    d$genus <- factor(d$genus, levels = rev(o$genus[order(o$rank, o$genus)]))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    d$log <- log10(d$pct)
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$genus, size = .data$pct, fill = .data$log)) +
      ggplot2::geom_point(shape = 21, colour = "grey30", show.legend = TRUE) +
      ggplot2::scale_size_area(max_size = 8, limits = c(0, max(ctx$all$pct, 1e-6)), name = "Mean %",
                             guide = ggplot2::guide_legend(order = 1)) +
      ggplot2::scale_fill_gradientn(colours = c("#2C7BB6", "#FFFFBF", "#D7191C"), limits = rng, name = "Mean % (log10)",
                                    guide = ggplot2::guide_colourbar(barwidth = ggplot2::unit(12, "lines"), order = 2)) +
      ggplot2::scale_y_discrete(labels = function(x) .italic(x, bold = bold)) +
      ggplot2::scale_x_discrete(drop = FALSE, labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = NULL) + .theme_cs()
  })
