.spec_07 <- function() list(
  id = "07", name = "core_heatmap", stage = 1, height = 1.6,
  title = "Core genera (present in every group)",
  caption = paste("Mean relative abundance (%) of the core genera in each group of {sample} libraries, log10 colour",
                  "scale (grey: absent); genera ordered by abundance x prevalence, top 50."),
  data = function(project, id) {
    sm <- project$summary[[id]]; G <- project$config$groups
    core <- utils::head(sm$core$genus, 50)
    if (!length(core)) return(data.frame())
    out <- expand.grid(group = G, genus = core, stringsAsFactors = FALSE)[, c("genus", "group")]
    bg <- sm$by_group
    out$pct <- 100 * bg$mean_rel[match(paste(out$genus, out$group), paste(bg$genus, bg$group))]
    out
  },
  plot = function(d, ctx) {
    pos <- ctx$all$pct[!is.na(ctx$all$pct) & ctx$all$pct > 0]
    rng <- if (length(pos)) range(log10(pos)) else c(-3, 2)
    d$genus <- factor(d$genus, levels = rev(unique(d$genus)))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    d$log <- ifelse(!is.na(d$pct) & d$pct > 0, log10(d$pct), NA_real_)
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$genus, fill = .data$log)) +
      ggplot2::geom_tile(colour = "white") +
      ggplot2::scale_fill_gradientn(colours = c("#2C7BB6", "#FFFFBF", "#D7191C"), limits = rng, na.value = "grey85",
                                    name = "Mean % (log10)") +
      ggplot2::scale_y_discrete(labels = .italic) +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = NULL) + .theme_cs() + ggplot2::theme(panel.grid = ggplot2::element_blank())
  })
