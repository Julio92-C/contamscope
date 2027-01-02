# Shared figure helpers: palette, labels, theme, panel assembly

# Taxon colours: Okabe-Ito (without black), then Paul Tol muted and light
.CS_COLOURS <- c("#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00", "#CC79A7",
                 "#332288", "#88CCEE", "#44AA99", "#117733", "#999933", "#DDCC77", "#CC6677", "#882255", "#AA4499",
                 "#77AADD", "#EE8866", "#BBCC33", "#FFAABB")
# Positions 21-40: Paul Tol vibrant, dark, pale and high-contrast colours (beyond 40: one grey)
.CS_COLOURS_2 <- c("#0077BB", "#33BBEE", "#009988", "#EE7733", "#CC3311", "#EE3377", "#222255", "#225555",
                   "#225522", "#666633", "#663333", "#BBCCEE", "#CCEEFF", "#CCDDAA", "#EEEEBB", "#FFCCCC",
                   "#004488", "#DDAA33", "#BB5566", "#99DDFF")
.CS_GREY_REST <- "#9E9E9E"
.CS_OTHER <- "#DDDDDD"
.CS_OTHER_NAME <- "Other"
.CS_GROUP_COLOURS <- c("#4DAF4A", "#377EB8", "#FF7F00", "#E41A1C", "#984EA3", "#A65628", "#F781BF", "#999999")

.by_mean <- function(m) names(m)[order(-m, names(m))]

# Mean relative abundance of each taxon at one rank, averaged over every classification (absent = 0).
# which = "analysis": filtered table, analysis libraries; "controls": prokaryote table, control libraries.
.rank_means <- function(project, rank, which = c("analysis", "controls")) {
  which <- match.arg(which)
  v <- list()
  for (id in names(project$filtered)) {
    fo <- project$filtered[[id]]
    libs <- if (which == "analysis") fo$analysis_libs else fo$controls
    tab <- if (which == "analysis") fo$filt else fo$raw
    libs <- intersect(libs, colnames(tab$counts))
    if (!length(libs)) next
    m <- cs_rank(tab, rank, libs)
    v[[id]] <- if (nrow(m)) rowMeans(cs_rel(m)) else numeric(0)
  }
  taxa <- sort(unique(unlist(lapply(v, names))))
  if (!length(taxa)) return(stats::setNames(numeric(0), character(0)))
  stats::setNames(vapply(taxa, function(t) mean(vapply(v, function(x) if (t %in% names(x)) x[[t]] else 0, 0)), 0), taxa)
}

.assign_colours <- function(taxa, rank, pinned) {
  if (!length(taxa)) return(data.frame(taxon = character(0), rank = character(0), order = integer(0),
                                       colour = character(0), source = character(0), stringsAsFactors = FALSE))
  col <- stats::setNames(rep(.CS_GREY_REST, length(taxa)), taxa)
  src <- stats::setNames(rep("auto", length(taxa)), taxa)
  pin <- intersect(names(pinned), taxa)
  col[pin] <- toupper(unlist(pinned[pin])); src[pin] <- "pinned"
  free <- setdiff(c(.CS_COLOURS, .CS_COLOURS_2), toupper(unlist(pinned)))
  rest <- setdiff(taxa, pin)
  k <- seq_len(min(length(rest), length(free)))
  col[rest[k]] <- free[k]
  data.frame(taxon = taxa, rank = rank, order = seq_along(taxa), colour = unname(col), source = unname(src),
             stringsAsFactors = FALSE)
}

#' The project's colour for each taxon
#'
#' One taxon-to-colour map shared by every figure, covering genera and species. Colours pinned in the
#' configuration's `palette` are kept; the other taxa take colours from a fixed list in order of abundance, and
#' taxa beyond the list are grey.
#'
#' @param project A `cs_project` after [cs_summary()].
#' @return Data frame with `taxon`, `rank`, `order`, `colour` and `source` (`"pinned"` or `"auto"`).
#' @export
cs_palette <- function(project) {
  .need(project, "summary", "cs_palette", "cs_summary")
  N <- project$config$top_n; pinned <- project$config$palette %||% list()
  ord <- function(rank, tops) {
    smp <- .by_mean(.rank_means(project, rank, "analysis"))
    ctrl <- .by_mean(.rank_means(project, rank, "controls"))
    first <- if (length(tops)) intersect(smp, tops) else smp
    unique(c(first, setdiff(utils::head(ctrl, N), first), smp, ctrl))
  }
  set_tops <- function(cg) if (is.null(cg)) character(0) else unlist(lapply(split(cg, paste(cg$comparison, cg$set)), function(x)
    utils::head(x$genus[x$mean_rel > 0][order(-x$mean_rel[x$mean_rel > 0], x$genus[x$mean_rel > 0])], N)))
  tops <- unique(unlist(lapply(project$summary, function(s) c(s$top$genus[s$top$mean_rel > 0], set_tops(s$comparison_genus)))))
  out <- .assign_colours(ord("genus", tops), "genus", pinned)
  # species shown in figure 11 come first, so they get their own colours
  sp_tops <- if (.has_species(project)) unique(unlist(lapply(names(project$summary), function(id)
    setdiff(.spec_11()$data(project, id)$species, c(.CS_OTHER_NAME, "unassigned"))))) else character(0)
  sp <- ord("species", sp_tops)
  if (length(sp)) out <- rbind(out, .assign_colours(sp, "species", pinned))
  rownames(out) <- NULL
  out
}

.group_colours <- function(cfg) {
  g <- cfg$groups
  col <- stats::setNames(rep_len(.CS_GROUP_COLOURS, length(g)), g)
  gc <- cfg$group_colours %||% list()
  if (length(gc)) col[names(gc)] <- toupper(unlist(gc))
  col
}

.cs_labels <- function(cfg) utils::modifyList(list(sample = "sample", samples = "samples", control = "control",
                                                    controls = "controls"), cfg$labels %||% list())

.fill_labels <- function(text, labs) {
  for (k in names(labs)) text <- gsub(paste0("{", k, "}"), labs[[k]], text, fixed = TRUE)
  text
}

.cap1 <- function(x) paste0(toupper(substring(x, 1, 1)), substring(x, 2))

# ggplot labels: taxon names italic, "Other" plain, `bold` taxa bold italic
# (bolditalic, because plotmath draws bold(italic(x)) as plain italic)
.italic <- function(x, plain = .CS_OTHER_NAME, bold = character(0))
  as.expression(lapply(as.character(x), function(t)
    if (t %in% plain) t else if (t %in% bold) bquote(bolditalic(.(t))) else bquote(italic(.(t)))))

# Colours for the taxa of one figure, in palette order; Other last
.taxon_colours <- function(taxa, pal) {
  taxa <- unique(as.character(taxa))
  known <- unique(pal$taxon[pal$taxon %in% setdiff(taxa, .CS_OTHER_NAME)])
  col <- stats::setNames(pal$colour[match(known, pal$taxon)], known)
  extra <- setdiff(taxa, c(known, .CS_OTHER_NAME))
  col <- c(col, stats::setNames(rep(.CS_GREY_REST, length(extra)), extra))
  # taxa without a project colour (beyond 40) borrow, in this figure only, colours no other taxon here uses
  rest <- names(col)[col == .CS_GREY_REST]
  free <- setdiff(c(.CS_COLOURS, .CS_COLOURS_2), col)
  k <- seq_len(min(length(rest), length(free)))
  col[rest[k]] <- free[k]
  if (.CS_OTHER_NAME %in% taxa) col <- c(col, stats::setNames(.CS_OTHER, .CS_OTHER_NAME))
  col
}

# Fill scale for taxa: one legend key each, except taxa beyond the palette (all grey), which share one key
.taxon_fill <- function(cols, rest = "Rarer genera", ncol = NULL, plain = character(0)) {
  grey <- names(cols)[cols == .CS_GREY_REST]
  br <- setdiff(names(cols), grey[-1])
  lab <- .italic(br, plain = c(.CS_OTHER_NAME, plain))
  if (length(grey)) lab[[match(grey[1], br)]] <- rest
  list(ggplot2::scale_fill_manual(values = cols, limits = names(cols), breaks = br, labels = lab, name = NULL),
       ggplot2::guides(fill = ggplot2::guide_legend(ncol = ncol)))
}

.theme_cs <- function() ggplot2::theme_minimal(base_size = 11) +
  ggplot2::theme(plot.title = ggplot2::element_text(hjust = 0.5, face = "bold"), legend.position = "top",
                 panel.grid.minor = ggplot2::element_blank(),
                 plot.background = ggplot2::element_rect(fill = "white", colour = NA))

# "classifier + reference"; when two classifications of a platform would share it, the id is appended
.panel_title <- function(cfg, id) {
  nm <- function(i) {
    cl <- cfg$classifications[[i]]
    parts <- as.character(c(cl$classifier, cl$reference))
    parts <- parts[!is.na(parts) & nzchar(parts)]
    if (length(parts)) paste(parts, collapse = " + ") else i
  }
  me <- nm(id); pf <- as.character(cfg$classifications[[id]]$platform)
  same <- Filter(function(i) i != id && identical(as.character(cfg$classifications[[i]]$platform), pf), names(cfg$classifications))
  if (any(vapply(same, nm, "") == me)) paste0(me, " (", id, ")") else me
}

.panel_chunks <- function(ids, size = 4) unname(split(ids, ceiling(seq_along(ids) / size)))
.panel_grid <- function(n) if (n == 1) c(1, 1) else if (n == 2) c(1, 2) else c(2, 2)
.fig_size <- function(n) { g <- .panel_grid(n); c(6.5 * g[2], 5.5 * g[1]) }   # width, height in inches

# Height (cm) of a plot's legend as drawn at the top, or 0 when it has none. Every panel of a figure
# shares the scale limits, so the first panel's legend is the figure's legend.
.legend_height_cm <- function(p) {
  g <- ggplot2::ggplotGrob(p + ggplot2::theme(legend.position = "top"))
  k <- grep("^guide-box", g$layout$name)
  if (!length(k)) return(0)
  h <- vapply(k, function(i) grid::convertHeight(grid::grobHeight(g$grobs[[i]]), "cm", valueOnly = TRUE), 0)
  max(h, 0)
}

# Panels A-D with one shared legend in its own row above them, so each panel's title (the
# classification) sits directly over its plot instead of being separated from it by the legend.
# guide_area() takes no tag, so the tags still run A, B, C, D over the panels.
.assemble <- function(plots, title, tags) {
  g <- .panel_grid(length(plots))
  ann <- patchwork::plot_annotation(title = title, tag_levels = list(tags),
    theme = ggplot2::theme(plot.title = ggplot2::element_text(hjust = 0.5, face = "bold", size = 14)))
  h <- .legend_height_cm(plots[[1]])
  if (h <= 0)
    return(patchwork::wrap_plots(plots, nrow = g[1], ncol = g[2]) + ann)
  slot <- c(LETTERS[1 + seq_along(plots)], rep("#", prod(g) - length(plots)))     # A = the legend row
  rows <- vapply(seq_len(g[1]), function(r) paste(slot[(r - 1) * g[2] + seq_len(g[2])], collapse = ""), "")
  patchwork::wrap_plots(c(list(patchwork::guide_area()), plots),
                        design = paste(c(strrep("A", g[2]), rows), collapse = "\n"), guides = "collect",
                        heights = grid::unit(c(h + 0.3, rep(1, g[1])), c("cm", rep("null", g[1])))) + ann &
    ggplot2::theme(legend.position = "top")
}

.empty_panel <- function(text = "no data") ggplot2::ggplot() +
  ggplot2::annotate("text", x = 0, y = 0, label = text) + ggplot2::theme_void()

.safe_name <- function(x) gsub("[^A-Za-z0-9_-]", "", x)
