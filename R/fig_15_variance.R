.spec_15 <- function() list(
  id = "15", name = "variance_explained", stage = 2,
  title = "Genus-composition variance explained, one variable at a time",
  caption = function(d, labs, cfg = NULL) paste0(
    "Share of genus-composition variance (R\u00b2, Bray-Curtis) attributable to each variable tested on its own,",
    " so this is a screen for confounding and not a model: the bars do not partition the variance and may sum",
    " past 100%. The permutation design is printed on each bar, because the p-values are not comparable across",
    " designs: a variable that changes within a cluster is permuted inside each one (the paired test), a",
    " property of the cluster has whole clusters exchanged, and the clustering variable itself is unrestricted.",
    " Bars are shaded where p is at or below 0.05."),
  applies = function(project) if (NROW(project$confound$variance)) NULL else
    "cs_confound has not run, so there is no variance screen to draw",
  data = function(project, id) {
    v <- project$confound$variance
    v <- v[v$classification == id, , drop = FALSE]
    if (!NROW(v)) return(data.frame())
    data.frame(variable = v$variable, r2 = 100 * v$r2, p = v$p,
               design = v$permutation %||% NA_character_,
               n = v$n, clusters = v$clusters %||% NA_integer_, stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    d <- d[order(d$r2), , drop = FALSE]
    d$variable <- factor(d$variable, levels = d$variable)
    sig <- c("p \u2264 0.05", "p > 0.05")
    d$sig <- ifelse(d$p <= 0.05, sig[1], sig[2])
    lab <- ifelse(is.na(d$design), sprintf("p = %.3g", d$p),
                  sprintf("p = %.3g  (%s)", d$p, d$design))
    ggplot2::ggplot(d, ggplot2::aes(.data$variable, .data$r2, fill = .data$sig)) +
      ggplot2::geom_col(width = 0.7, show.legend = TRUE) +
      ggplot2::geom_text(ggplot2::aes(label = lab), hjust = -0.05, size = 2.9, colour = "grey25") +
      ggplot2::scale_fill_manual(values = stats::setNames(c("#1F77B4", "#CFCFCF"), sig),
                                 name = NULL, drop = FALSE) +
      ggplot2::scale_y_continuous(expand = ggplot2::expansion(mult = c(0, 0.42))) +
      ggplot2::coord_flip() +
      ggplot2::labs(x = NULL, y = "Variance explained (R\u00b2, %)") + .theme_cs()
  })
