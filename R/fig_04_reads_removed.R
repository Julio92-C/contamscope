.STEP_COLOURS <- c(`non-bacterial / unassigned` = "#999999", unclassified = "#BDBDBD", host = "#A65628",
                   `other non-bacterial` = "#737373", `taxon below read minimum` = "#984EA3",
                   `removed genera` = "#FF7F00", decontam = "#E41A1C", `decontam (precomputed)` = "#E41A1C", SCRuB = "#F781BF",
                   `libraries below depth` = "#377EB8", retained = "#4DAF4A")

.spec_04 <- function() list(
  id = "04", name = "reads_removed", stage = 1, single_panel = TRUE,
  title = "Reads removed by the filter (% of {sample} reads)",
  caption = "Share of {sample} reads removed at each filter step, one bar per classification; the steps add up to 100%.",
  data = function(project, id) {
    st <- project$filtered[[id]]$steps
    data.frame(step = st$step, reads = st$reads, pct = st$pct, stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    d$label <- vapply(d$classification, function(id) .panel_title(ctx$cfg, id), "")
    d$label <- factor(d$label, levels = rev(unique(d$label)))
    d$step <- factor(d$step, levels = intersect(names(.STEP_COLOURS), unique(d$step)))
    ggplot2::ggplot(d, ggplot2::aes(x = .data$pct, y = .data$label, fill = .data$step)) +
      ggplot2::geom_col(width = 0.7, position = ggplot2::position_stack(reverse = TRUE)) +
      ggplot2::scale_fill_manual(values = .STEP_COLOURS, name = NULL) +
      ggplot2::labs(x = .fill_labels("% of {sample} reads", ctx$labs), y = NULL) + .theme_cs()
  })
