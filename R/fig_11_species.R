.has_species <- function(project) any(vapply(project$filtered, function(fo) any(!is.na(fo$filt$lineage$species)), TRUE))

# Rows a species figure counts: every row, or only those assigned to a species (species_unassigned: drop)
.species_rows <- function(cfg, li) if (identical(cfg$species_unassigned, "drop")) !is.na(li$species) else rep(TRUE, nrow(li))
.unassigned_note <- function(cfg) if (identical(cfg$species_unassigned, "drop"))
  "reads the classifier left above species rank are not counted, so shares are of the reads assigned to a species" else
  "reads without a species as unassigned"

# names used inside label_bquote()
utils::globalVariables(c(".", "genus", "italic"))

.spec_11 <- function() list(
  id = "11", name = "species_within_genus", stage = 2,
  title = "Species within the top genera ({sample} libraries)",
  caption = function(d, labs, cfg) .fill_labels(paste0("Share of each genus's reads assigned to each species: mean over ",
    "the {sample} libraries of each group with reads in the genus; the four most abundant genera with species ",
    "assignments, top 5 species each, the rest as Other; ", .unassigned_note(cfg), "."), labs),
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
      rows <- which(li$genus %in% gn & .species_rows(project$config, li))
      sp <- ifelse(is.na(li$species[rows]), "unassigned", li$species[rows])
      m <- rowsum(fo$filt$counts[rows, libs, drop = FALSE], sp)
      m <- m[, colSums(m) > 0, drop = FALSE]                  # libraries with reads in the genus
      if (!ncol(m)) next
      sh <- sweep(m, 2, colSums(m), "/")                      # within-genus share per library
      keep <- utils::head(setdiff(.by_mean(rowMeans(sh)), "unassigned"), 5)
      lab <- ifelse(rownames(sh) %in% keep, rownames(sh), ifelse(rownames(sh) == "unassigned", "unassigned", .CS_OTHER_NAME))
      sh <- rowsum(sh, lab)
      g_of <- sm$grp[match(colnames(sh), libs)]
      for (g in G) {
        l <- g_of %in% g
        if (!any(l)) next
        v <- rowMeans(sh[, l, drop = FALSE])
        out[[length(out) + 1]] <- data.frame(genus = gn, group = g, species = names(v), libraries = sum(l),
                                             pct = 100 * unname(v), stringsAsFactors = FALSE)
      }
    }
    if (!length(out)) return(data.frame())
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$species, ctx$pal[ctx$pal$rank == "species", , drop = FALSE])
    if ("unassigned" %in% names(cols)) cols["unassigned"] <- "#F2F2F2"
    d$species <- factor(d$species, levels = names(cols))
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    d$genus <- factor(d$genus, levels = unique(d$genus))
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$pct, fill = .data$species)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      ggplot2::facet_wrap(ggplot2::vars(.data$genus), labeller = ggplot2::label_bquote(italic(.(as.character(genus))))) +
      .taxon_fill(cols, "Rarer species", ctx$legend_ncol, plain = "unassigned") +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = "Share of the genus's reads (%)") + .theme_cs()
  })
