.spec_09 <- function() list(
  id = "09", name = "upset", stage = 2,
  title = "Genera shared between groups ({sample} libraries)",
  caption = paste("Number of genera found in exactly each combination of groups of {sample} libraries (dots below the",
                  "bars); the 20 largest combinations."),
  data = function(project, id) {
    it <- project$summary[[id]]$intersections; G <- project$config$groups
    if (is.null(it) || !nrow(it)) return(data.frame())
    it <- it[nzchar(it$groups), , drop = FALSE]
    it <- utils::head(it[order(-it$genera, it$groups), , drop = FALSE], 20)
    if (!nrow(it)) return(data.frame())
    sets <- strsplit(it$groups, " & ", fixed = TRUE)
    data.frame(intersection = rep(it$groups, each = length(G)), position = rep(seq_len(nrow(it)), each = length(G)),
               genera = rep(it$genera, each = length(G)), group = rep(G, nrow(it)),
               member = unlist(lapply(sets, function(s) G %in% s)), stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    G <- ctx$cfg$groups
    m <- max(d$genera); gap <- 0.6 * m / length(G)
    d$y <- -match(d$group, G) * gap
    bars <- unique(d[, c("position", "genera")])
    on <- d[d$member, , drop = FALSE]
    seg <- do.call(rbind, lapply(split(on, on$position), function(x)
      data.frame(position = x$position[1], lo = min(x$y), hi = max(x$y))))
    d$dot <- ifelse(d$member, d$group, NA)
    br <- pretty(c(0, m)); br <- br[br <= m * 1.1]
    ggplot2::ggplot() +
      ggplot2::geom_col(data = bars, ggplot2::aes(.data$position, .data$genera), fill = "grey35", width = 0.7) +
      ggplot2::geom_text(data = bars, ggplot2::aes(.data$position, .data$genera, label = .data$genera), vjust = -0.4, size = 3) +
      ggplot2::geom_segment(data = seg, ggplot2::aes(x = .data$position, xend = .data$position, y = .data$lo, yend = .data$hi),
                            colour = "grey30", linewidth = 0.6) +
      ggplot2::geom_point(data = d, ggplot2::aes(.data$position, .data$y, colour = .data$dot), size = 2.8) +
      ggplot2::scale_colour_manual(values = ctx$groups, na.value = "grey85", guide = "none") +
      ggplot2::scale_y_continuous(breaks = c(br, -seq_along(G) * gap), labels = c(br, G),
                                  expand = ggplot2::expansion(mult = c(0.03, 0.08))) +
      ggplot2::scale_x_continuous(breaks = NULL) +
      ggplot2::labs(x = NULL, y = "Genera") + .theme_cs() + ggplot2::theme(panel.grid.major.x = ggplot2::element_blank())
  })
