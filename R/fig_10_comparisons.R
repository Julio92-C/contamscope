.spec_10 <- function() list(
  id = "10", name = "comparisons", stage = 2,
  title = "Top genera per comparison set ({sample} libraries)",
  caption = paste("Mean relative abundance in each comparison set of {sample} libraries (with the matched reference-group",
                  "libraries of the same patients where configured): the top genera of each set; the rest are grouped as Other."),
  applies = function(project) if (length(project$config$comparisons)) NULL else "no comparisons configured",
  data = function(project, id) {
    cg <- project$summary[[id]]$comparison_genus; N <- project$config$top_n
    if (is.null(cg) || !nrow(cg)) return(data.frame())
    sets <- unique(cg[, c("comparison", "set")])
    out <- lapply(seq_len(nrow(sets)), function(i) {
      x <- cg[cg$comparison == sets$comparison[i] & cg$set == sets$set[i] & cg$mean_rel > 0, , drop = FALSE]
      x <- utils::head(x[order(-x$mean_rel, x$genus), , drop = FALSE], N)
      rbind(data.frame(comparison = sets$comparison[i], set = sets$set[i], genus = x$genus, rank = seq_len(nrow(x)),
                       pct = 100 * x$mean_rel, stringsAsFactors = FALSE),
            data.frame(comparison = sets$comparison[i], set = sets$set[i], genus = .CS_OTHER_NAME, rank = NA_integer_,
                       pct = max(0, 100 - 100 * sum(x$mean_rel)), stringsAsFactors = FALSE))
    })
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$genus, ctx$pal)
    d$genus <- factor(d$genus, levels = names(cols))
    d$set <- factor(d$set, levels = unique(d$set))
    ggplot2::ggplot(d, ggplot2::aes(.data$set, .data$pct, fill = .data$genus)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      ggplot2::facet_wrap(ggplot2::vars(.data$comparison), scales = "free_x") +
      ggplot2::scale_fill_manual(values = cols, limits = names(cols), labels = .italic, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::scale_x_discrete(labels = function(x) vapply(x, function(s) paste(strwrap(s, 14), collapse = "\n"), "")) +
      ggplot2::labs(x = NULL, y = "Mean relative abundance (%)") + .theme_cs()
  })
