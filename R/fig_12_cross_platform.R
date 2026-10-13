# One figure for the project: the first classification of the first platform against the first of every other platform
.spec_12 <- function() list(
  id = "12", name = "cross_platform", stage = 2, project_level = TRUE,
  title = "Agreement between platforms ({sample} libraries)",
  caption = paste("A: mean relative abundance of each genus in the {sample} libraries sequenced on both platforms",
                  "(log10 of % + 0.01; dashed line: equal shares; rho: Spearman over the genera found on both). B: median Bray-Curtis dissimilarity between the two",
                  "platforms for the same library and for different libraries, per classification."),
  applies = function(project) {
    cfg <- project$config
    pf <- unique(vapply(cfg$classifications[names(project$summary)], function(x) as.character(x$platform), ""))
    if (length(pf) < 2) return("needs two platforms")
    if (is.null(project$robust)) return("needs cs_robust")
    if (is.null(project$robust$cross) || !nrow(project$robust$cross)) return("fewer than 3 libraries shared by two platforms")
    NULL
  },
  data = function(project, id = NULL) {
    cr <- project$robust$cross; sm <- project$summary
    if (is.null(cr) || !nrow(cr)) return(data.frame())
    ref <- cr$reference[1]
    # panel A: per other platform, its first classification (config order) that cs_robust compared
    pf <- vapply(project$config$classifications, function(x) as.character(x$platform), "")
    cand <- names(pf)[names(pf) %in% cr$classification]
    first <- cand[!duplicated(pf[cand])]
    a <- lapply(first, function(q) {
      libs <- intersect(sm[[ref]]$libs, sm[[q]]$libs)
      x <- rowMeans(sm[[ref]]$rel[, libs, drop = FALSE]); y <- rowMeans(sm[[q]]$rel[, libs, drop = FALSE])
      g <- sort(union(names(x)[x > 0], names(y)[y > 0]))
      data.frame(panel = "A", reference = ref, classification = q, genus = g,
                 x = 100 * ifelse(g %in% names(x), x[g], 0), y = 100 * ifelse(g %in% names(y), y[g], 0),
                 measure = NA_character_, value = NA_real_, rho = cr$spearman_rho[cr$classification == q],
                 libraries = length(libs), stringsAsFactors = FALSE)
    })
    b <- data.frame(panel = "B", reference = ref, classification = rep(cr$classification, 2), genus = NA_character_,
                    x = NA_real_, y = NA_real_, measure = rep(c("same library", "different libraries"), each = nrow(cr)),
                    value = c(cr$bray_curtis_paired, cr$bray_curtis_unpaired), rho = NA_real_,
                    libraries = rep(cr$paired_libraries, 2), stringsAsFactors = FALSE)
    out <- rbind(do.call(rbind, a), b)
    rownames(out) <- NULL
    out
  },
  plot = function(d, ctx) {
    cfg <- ctx$cfg
    pf <- function(i) as.character(cfg$classifications[[i]]$platform)
    a <- d[d$panel == "A", , drop = FALSE]; b <- d[d$panel == "B", , drop = FALSE]
    a$facet <- sprintf("%s vs %s (rho = %.2f, %d libraries)", pf(a$reference[1]),
                       vapply(a$classification, pf, ""), a$rho, a$libraries)
    a$lx <- log10(a$x + 0.01); a$ly <- log10(a$y + 0.01)
    top <- do.call(rbind, lapply(split(a, a$facet), function(z) utils::head(z[order(-pmax(z$x, z$y)), ], 8)))
    pa <- ggplot2::ggplot(a, ggplot2::aes(.data$lx, .data$ly)) +
      ggplot2::geom_abline(slope = 1, intercept = 0, linetype = "dashed", colour = "grey50") +
      ggplot2::geom_point(colour = "grey30", alpha = 0.7, size = 1.6) +
      ggplot2::geom_text(data = top, ggplot2::aes(label = .data$genus), fontface = "italic", size = 2.8, vjust = -0.7,
                         check_overlap = TRUE) +
      ggplot2::facet_wrap(ggplot2::vars(.data$facet)) +
      ggplot2::scale_x_continuous(expand = ggplot2::expansion(mult = 0.12)) +
      ggplot2::scale_y_continuous(expand = ggplot2::expansion(mult = 0.08)) +
      ggplot2::labs(x = sprintf("%s: log10(mean %% + 0.01)", pf(a$reference[1])), y = "Other platform: log10(mean % + 0.01)") +
      .theme_cs()
    b$label <- vapply(b$classification, function(i) paste0(pf(i), ": ", .panel_title(cfg, i)), "")
    b$measure <- factor(b$measure, levels = c("same library", "different libraries"))
    pb <- ggplot2::ggplot(b, ggplot2::aes(.data$value, .data$label, fill = .data$measure)) +
      ggplot2::geom_col(position = ggplot2::position_dodge(width = 0.8), width = 0.75, show.legend = TRUE) +
      ggplot2::scale_fill_manual(values = c("same library" = "#0072B2", "different libraries" = "#BBBBBB"), name = NULL) +
      ggplot2::scale_x_continuous(limits = c(0, 1)) +
      ggplot2::labs(x = "Median Bray-Curtis dissimilarity", y = NULL) + .theme_cs()
    patchwork::wrap_plots(pa, pb, nrow = 1, widths = c(1.2, 1))
  })
