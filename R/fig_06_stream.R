.spec_06 <- function() list(
  id = "06", name = "stream", stage = 1,
  title = "Composition along the groups ({sample} libraries)",
  caption = paste("Relative abundance in each {sample} library, ordered by group; genera are the union of each",
                  "group's top genera, the rest are grouped as Other."),
  data = function(project, id) {
    sm <- project$summary[[id]]; rel <- sm$rel; G <- project$config$groups
    taxa <- unique(sm$top$genus[sm$top$mean_rel > 0])
    if (!length(taxa) || !length(sm$libs)) return(data.frame())
    lead <- taxa[which.max(rowMeans(rel[taxa, , drop = FALSE]))]
    o <- order(match(sm$grp, G), -rel[lead, sm$libs], sm$libs)
    libs <- sm$libs[o]; grp <- sm$grp[o]
    m <- rbind(rel[taxa, libs, drop = FALSE], Other = colSums(rel[setdiff(rownames(rel), taxa), libs, drop = FALSE]))
    data.frame(sample = rep(libs, each = nrow(m)), group = rep(grp, each = nrow(m)),
               position = rep(seq_along(libs), each = nrow(m)), genus = rep(rownames(m), times = length(libs)),
               pct = 100 * as.vector(m), stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$genus, ctx$pal)
    d$genus <- factor(d$genus, levels = names(cols))
    rng <- do.call(rbind, lapply(split(d$position, d$group), function(x) data.frame(lo = min(x), hi = max(x))))
    rng$group <- rownames(rng); rng <- rng[order(rng$lo), ]
    ggplot2::ggplot(d, ggplot2::aes(.data$position, .data$pct, fill = .data$genus)) +
      ggplot2::geom_area(position = ggplot2::position_stack(reverse = TRUE), colour = NA, show.legend = TRUE) +
      ggplot2::geom_vline(xintercept = utils::head(rng$hi, -1) + 0.5, colour = "white", linewidth = 0.8) +
      ggplot2::scale_x_continuous(breaks = (rng$lo + rng$hi) / 2, labels = gsub(" ", "\n", rng$group), expand = c(0, 0)) +
      ggplot2::scale_y_continuous(expand = c(0, 0)) +
      ggplot2::scale_fill_manual(values = cols, limits = names(cols), labels = .italic, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::labs(x = NULL, y = "Relative abundance (%)") + .theme_cs()
  })
