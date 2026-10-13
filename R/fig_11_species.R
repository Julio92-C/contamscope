.has_species <- function(project) any(vapply(project$filtered, function(fo) any(!is.na(fo$filt$lineage$species)), TRUE))

.spec_11 <- function() list(
  id = "11", name = "species_within_genus", stage = 2,
  title = "Species within the top genera ({sample} libraries)",
  caption = paste("Share of each genus's reads assigned to each species, pooled over the {sample} libraries of each",
                  "group; the four most abundant genera with species assignments, top 5 species each, the rest as Other."),
  applies = function(project) if (.has_species(project)) NULL else "no species rank in any classification",
  data = function(project, id) {
    fo <- project$filtered[[id]]; sm <- project$summary[[id]]; G <- project$config$groups
    li <- fo$filt$lineage; libs <- sm$libs
    ok <- !is.na(li$genus) & !is.na(li$species)
    if (!any(ok) || !length(libs)) return(data.frame())
    gm <- rowMeans(sm$rel)
    genera <- utils::head(.by_mean(gm[names(gm) %in% unique(li$genus[ok])]), 4)
    out <- list()
    for (gn in genera) {
      rows <- which(li$genus %in% gn)
      sp <- ifelse(is.na(li$species[rows]), .CS_OTHER_NAME, li$species[rows])
      m <- rowsum(fo$filt$counts[rows, libs, drop = FALSE], sp)
      keep <- utils::head(setdiff(.by_mean(rowSums(m)), .CS_OTHER_NAME), 5)
      m <- rowsum(m, ifelse(rownames(m) %in% keep, rownames(m), .CS_OTHER_NAME))
      for (g in G) {
        l <- libs[sm$grp %in% g]
        v <- if (length(l)) rowSums(m[, l, drop = FALSE]) else 0
        if (sum(v) == 0) next
        out[[length(out) + 1]] <- data.frame(genus = gn, group = g, species = names(v), reads = unname(v),
                                             pct = 100 * unname(v) / sum(v), stringsAsFactors = FALSE)
      }
    }
    if (!length(out)) return(data.frame())
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$species, ctx$pal[ctx$pal$rank == "species", , drop = FALSE])
    d$species <- factor(d$species, levels = names(cols))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    d$genus <- factor(d$genus, levels = unique(d$genus))
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$pct, fill = .data$species)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      ggplot2::facet_wrap(ggplot2::vars(.data$genus), labeller = ggplot2::label_bquote(italic(.(as.character(genus))))) +
      ggplot2::scale_fill_manual(values = cols, limits = names(cols), labels = .italic, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = "Share of the genus's reads (%)") + .theme_cs()
  })
