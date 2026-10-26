.spec_02 <- function() list(
  id = "02", name = "controls_composition", stage = 1,
  title = "Genus composition of the {controls}",
  caption = function(d, labs) {
    ty <- unique(d[, c("control", "control_type")])
    ty$control_type[is.na(ty$control_type) | !nzchar(ty$control_type)] <- "type not given"
    parts <- vapply(split(ty$control, ty$control_type), function(x) paste(x, collapse = ", "), "")
    paste0(.cap1(labs$controls), " by type: ", paste(names(parts), parts, sep = ": ", collapse = "; "),
           ". Bars show the top genera of the ", labs$controls, " (reads below each code); the rest are grouped as Other.")
  },
  data = function(project, id) {
    fo <- project$filtered[[id]]; s <- project$samples; N <- project$config$top_n
    # sample-sheet order is arbitrary; show the controls in their own numbering (CTRL1 ... CTRL10),
    # which is how the lab refers to them and how the metadata lists them
    ctrl <- .nat_sort(intersect(fo$controls, colnames(fo$raw$counts)))
    if (!length(ctrl)) return(data.frame())
    gm <- cs_rank(fo$raw, "genus", ctrl)
    if (!nrow(gm)) return(data.frame())
    rel <- cs_rel(gm)
    mr <- rowMeans(rel)
    top <- utils::head(.by_mean(mr), N)
    keep <- rbind(rel[top, , drop = FALSE], Other = colSums(rel[setdiff(rownames(rel), top), , drop = FALSE]))
    reads <- colSums(fo$raw$counts[, ctrl, drop = FALSE])
    data.frame(control = rep(ctrl, each = nrow(keep)),
               control_type = rep(as.character(s$control_type[match(ctrl, s$sample_code)]), each = nrow(keep)),
               reads = rep(unname(reads), each = nrow(keep)),
               unit = if (identical(attr(fo$raw_all, "units"), "relative")) " ppm" else "",
               genus = rep(rownames(keep), times = length(ctrl)),
               pct = 100 * as.vector(keep), stringsAsFactors = FALSE)
  },
  plot = function(d, ctx) {
    cols <- .taxon_colours(ctx$all$genus, ctx$pal)
    d$genus <- factor(d$genus, levels = names(cols))
    lab <- unique(d[, c("control", "reads", "unit")])
    d$x <- factor(d$control, levels = lab$control,
                  labels = sprintf("%s\n(%s%s)", lab$control, format(lab$reads, big.mark = ",", trim = TRUE), lab$unit))
    ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$pct, fill = .data$genus)) +
      ggplot2::geom_col(width = 0.8, position = ggplot2::position_stack(reverse = TRUE), show.legend = TRUE) +
      .taxon_fill(cols, "Rarer genera", ctx$legend_ncol) +
      ggplot2::labs(x = NULL, y = "% of reads") + .theme_cs() +
      ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 90, vjust = 0.5, hjust = 1, size = 8))
  })
