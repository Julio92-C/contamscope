.spec_03 <- function() list(
  id = "03", name = "control_vs_sample", stage = 1, height = 1.3,
  title = "Genera found in the {controls}: {control} and {sample} libraries",
  caption = paste("Prevalence (% of libraries) and mean share of reads in {control} and {sample} libraries for the",
                  "genera found in the {controls} (top 25 by {control} prevalence), in the table decontam scored.",
                  "Bold: removed by decontam."),
  data = function(project, id) {
    fo <- project$filtered[[id]]; tab <- fo$decontam_input$table
    ctrl <- intersect(fo$controls, colnames(tab$counts)); smp <- intersect(fo$sample_libs, colnames(tab$counts))
    if (!length(ctrl) || !length(smp)) return(data.frame())
    gm <- cs_rank(tab, "genus", c(smp, ctrl))
    if (!nrow(gm)) return(data.frame())
    rel <- cs_rel(gm)
    g <- rownames(gm)[rowSums(gm[, ctrl, drop = FALSE] > 0) > 0]
    if (!length(g)) return(data.frame())
    pc <- rowMeans(gm[g, ctrl, drop = FALSE] > 0); ps <- rowMeans(gm[g, smp, drop = FALSE] > 0)
    sc <- .control_mean(gm[, ctrl, drop = FALSE])[g]; ss <- rowMeans(rel[g, smp, drop = FALSE])
    g <- utils::head(g[order(-pc, -sc, g)], 25)
    fl <- fo$flags
    flagged <- if (is.null(fl)) character(0) else as.character(fl$taxon[fl$contaminant & fl$level == "genus"])
    one <- function(set, measure, v) data.frame(genus = g, set = set, measure = measure, value = 100 * unname(v[g]),
                                                stringsAsFactors = FALSE)
    out <- rbind(one("control", "prevalence", pc), one("sample", "prevalence", ps),
                 one("control", "share", sc), one("sample", "share", ss))
    out$flagged <- out$genus %in% flagged
    out
  },
  plot = function(d, ctx) {
    labs <- ctx$labs
    set_names <- c(.cap1(labs$controls), .cap1(labs$samples))
    bold <- unique(d$genus[d$flagged])
    d$genus <- factor(d$genus, levels = rev(unique(d$genus)))
    d$set <- factor(d$set, levels = c("control", "sample"), labels = set_names)
    d$measure <- factor(d$measure, levels = c("prevalence", "share"),
                        labels = c("Prevalence (% of libraries)", "Mean share of reads (%)"))
    ggplot2::ggplot(d, ggplot2::aes(.data$value, .data$genus, fill = .data$set)) +
      ggplot2::geom_col(position = ggplot2::position_dodge(width = 0.8), width = 0.75, show.legend = TRUE) +
      ggplot2::facet_wrap(ggplot2::vars(.data$measure), scales = "free_x") +
      ggplot2::scale_y_discrete(labels = function(x) .italic(x, bold = bold)) +
      ggplot2::scale_fill_manual(values = stats::setNames(c("#7F7F7F", "#1F78B4"), set_names), limits = set_names, name = NULL) +
      ggplot2::guides(fill = ggplot2::guide_legend(ncol = ctx$legend_ncol)) +
      ggplot2::labs(x = NULL, y = NULL) + .theme_cs()
  })
