# The other classification on the same platform with the same classifier and a different reference (first in config order)
.reference_partner <- function(cfg, id) {
  cl <- cfg$classifications; me <- cl[[id]]
  same <- function(a, b) identical(as.character(a %||% NA), as.character(b %||% NA))
  for (o in setdiff(names(cl), id)) {
    x <- cl[[o]]
    if (same(x$platform, me$platform) && same(x$classifier, me$classifier) && !is.na(x$reference %||% NA) &&
        !is.na(me$reference %||% NA) && !same(x$reference, me$reference)) return(o)
  }
  NULL
}

.spec_13 <- function() list(
  id = "13", name = "reference_share", stage = 2,
  title = "Reads in genera found with both references ({sample} libraries)",
  caption = function(d, labs) paste0("Mean share of each ", labs$sample, " library's reads in genera that the other reference ",
                                     "(same classifier and platform) also finds in the same library, ",
                                     "against genera found with this reference only, per group."),
  applies = function(project) {
    cl <- project$config$classifications
    ok <- any(vapply(names(cl), function(i) !is.null(.reference_partner(project$config, i)), TRUE))
    if (ok) NULL else "no platform has two references for the same classifier"
  },
  data = function(project, id) {
    o <- .reference_partner(project$config, id)
    if (is.null(o) || is.null(project$summary[[o]])) return(data.frame())
    sm <- project$summary[[id]]; G <- project$config$groups
    # a genus counts as "both" in a library when the other reference also assigns reads to it in that same library
    # (its prokaryote table, before the filter, so filter differences are not read as reference differences)
    raw <- project$filtered[[o]]$raw
    libs <- intersect(sm$libs, colnames(raw$counts))
    if (!length(libs)) return(data.frame())
    P <- cs_rank(raw, "genus", libs)
    both <- vapply(libs, function(k) sum(sm$rel[rownames(sm$rel) %in% rownames(P)[P[, k] > 0], k]), 0)
    grp <- sm$grp[match(libs, sm$libs)]
    out <- lapply(G[G %in% grp], function(g) {
      b <- 100 * mean(both[grp %in% g])
      data.frame(group = g, other = o, libraries = sum(grp %in% g), category = c("both", "this only"), pct = c(b, 100 - b), stringsAsFactors = FALSE)
    })
    do.call(rbind, out)
  },
  plot = function(d, ctx) {
    lv <- c("both", "this only"); nm <- c("Genera found with both references", "Genera found with this reference only")
    d$category <- factor(d$category, levels = lv, labels = nm)
    d$group <- factor(d$group, levels = ctx$cfg$groups)
    ggplot2::ggplot(d, ggplot2::aes(.data$group, .data$pct, fill = .data$category)) +
      ggplot2::geom_col(width = 0.75, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      ggplot2::scale_fill_manual(values = stats::setNames(c("#7F7F7F", "#E69F00"), nm), limits = nm, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = 1)) +
      ggplot2::scale_x_discrete(labels = function(x) gsub(" ", "\n", x)) +
      ggplot2::labs(x = NULL, y = "Mean share of reads (%)") + .theme_cs()
  })
