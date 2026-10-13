.spec_05 <- function() list(
  id = "05", name = "top_genera", stage = 1,
  title = "Top genera per group ({sample} libraries)",
  caption = function(d, labs) paste0("Mean relative abundance per group of ", labs$sample,
                                     " libraries: the top genera of each group; the rest are grouped as Other."),
  data = function(project, id) {
    sm <- project$summary[[id]]
    has <- sm$groups$group[sm$groups$libraries > 0]
    tp <- sm$top[sm$top$group %in% has & sm$top$mean_rel > 0, , drop = FALSE]
    if (!nrow(tp)) return(data.frame())
    other <- vapply(has, function(g) 100 - 100 * sum(tp$mean_rel[tp$group == g]), 0)
    rbind(data.frame(group = tp$group, genus = tp$genus, rank = tp$rank, pct = 100 * tp$mean_rel, stringsAsFactors = FALSE),
          data.frame(group = has, genus = .CS_OTHER_NAME, rank = NA_integer_, pct = pmax(0, unname(other)),
                     stringsAsFactors = FALSE))
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$genus, ctx$pal)
    d$genus <- factor(d$genus, levels = names(cols))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$pct, fill = .data$genus)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      ggplot2::scale_fill_manual(values = cols, limits = names(cols), labels = .italic, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = "Mean relative abundance (%)") + .theme_cs()
  })
