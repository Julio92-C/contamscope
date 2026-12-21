.spec_14 <- function() list(
  id = "14", name = "top_species", stage = 2,
  title = "Top species per group ({sample} libraries)",
  caption = function(d, labs, cfg) paste0("Mean relative abundance per group of ", labs$sample,
    " libraries at species level: the top species of each group; the rest are grouped as Other; ",
    sub("reads without a species as unassigned", "reads the classifier left without a species as unassigned",
        .unassigned_note(cfg)), ". Each patient's libraries are averaged before the",
    " group mean, as elsewhere in this report. Figure 05 is the same view at genus level."),
  applies = function(project) if (.has_species(project)) NULL else "no species rank in any classification",
  data = function(project, id) {
    fo <- project$filtered[[id]]; sm <- project$summary[[id]]
    cfg <- project$config; N <- cfg$top_n; G <- cfg$groups
    libs <- sm$libs
    if (!length(libs)) return(data.frame())
    li <- fo$filt$lineage; k <- .species_rows(cfg, li)
    sp <- ifelse(is.na(li$species[k]), "unassigned", li$species[k])
    m <- rowsum(fo$filt$counts[k, libs, drop = FALSE], sp)
    m <- m[rowSums(m) > 0, , drop = FALSE]
    if (!nrow(m)) return(data.frame())
    # a library with no reads at species rank (possible once unassigned reads are left out) has no
    # species composition: leave it out rather than average it in as zeros
    has <- colSums(m) > 0
    libs <- libs[has]; grp <- sm$grp[has]; m <- m[, has, drop = FALSE]
    rel <- cs_rel(m)
    pat <- project$samples$patient[match(libs, project$samples$sample_code)]
    out <- list()
    for (g in G) {
      l <- libs[grp %in% g]
      if (!length(l)) next
      pm <- .by_patient(rel, l, pat[match(l, libs)])
      mr <- rowMeans(pm)
      named <- setdiff(.by_mean(mr), "unassigned")
      top <- utils::head(named, N)
      lab <- ifelse(names(mr) %in% top, names(mr),
                    ifelse(names(mr) == "unassigned", "unassigned", .CS_OTHER_NAME))
      v <- tapply(mr, lab, sum)
      out[[length(out) + 1]] <- data.frame(group = g, species = names(v),
        rank = match(names(v), top), patients = ncol(pm), pct = 100 * unname(v), stringsAsFactors = FALSE)
    }
    if (!length(out)) return(data.frame())
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$species, ctx$pal[ctx$pal$rank == "species", , drop = FALSE])
    if ("unassigned" %in% names(cols)) cols["unassigned"] <- "#F2F2F2"
    d$species <- factor(d$species, levels = names(cols))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$pct, fill = .data$species)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      .taxon_fill(cols, "Rarer species", ctx$legend_ncol, plain = "unassigned") +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = "Mean relative abundance (%)") + .theme_cs()
  })
