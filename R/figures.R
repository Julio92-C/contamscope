# cs_figures: draws every applicable figure (spec 2026-10-12-report-figures-design.md)

# Every .spec_NN() defined in the package, in figure order
.cs_figure_specs <- function() {
  ns <- environment(.cs_figure_specs)
  f <- sprintf(".spec_%02d", 1:15)
  f <- f[vapply(f, exists, logical(1), envir = ns, inherits = FALSE)]
  lapply(f, function(x) get(x, envir = ns)())
}

.fig_row <- function(sp, title, status, reason = "", platform = NA_character_, file = NA_character_,
                     data_file = NA_character_, caption = NA_character_)
  data.frame(id = sp$id, stage = sp$stage, platform = platform, file = file, data_file = data_file, title = title,
             caption = caption, status = status, reason = reason, stringsAsFactors = FALSE)

.fig_caption <- function(sp, d, labs, cfg = NULL) {
  if (!is.function(sp$caption)) return(.fill_labels(sp$caption %||% "", labs))
  if (length(formals(sp$caption)) >= 3) sp$caption(d, labs, cfg) else sp$caption(d, labs)
}

# A figure for the whole project (not per platform): one file, no platform suffix, panels drawn by the spec
.draw_project <- function(sp, project, title, dir, ctx0) {
  d <- sp$data(project)
  if (is.null(d) || !nrow(d)) return(.fig_row(sp, title, "skipped", "no data"))
  sz <- c(13, 5.5)
  fig <- sp$plot(d, c(ctx0, list(all = d, legend_ncol = 2))) +
    patchwork::plot_annotation(title = title, tag_levels = "A",
      theme = ggplot2::theme(plot.title = ggplot2::element_text(hjust = 0.5, face = "bold", size = 14)))
  stem <- sprintf("%s_%s", sp$id, sp$name)
  png <- paste0(stem, ".png"); csv <- paste0(stem, "_data.csv")
  ggplot2::ggsave(file.path(dir, png), fig, width = sz[1], height = sz[2], dpi = 300, bg = "white")
  utils::write.csv(d, file.path(dir, csv), row.names = FALSE)
  .fig_row(sp, title, "written", "", NA_character_, png, csv, .fig_caption(sp, d, ctx0$labs, ctx0$cfg))
}

# One output file: the given classifications of one platform (k = file number, for _p2 and tags E-H)
.draw_one <- function(sp, project, ids, pf, k, stem, title, dir, ctx0) {
  offset <- (k - 1) * 4
  single <- isTRUE(sp$single_panel)
  parts <- lapply(seq_along(ids), function(j) {
    x <- sp$data(project, ids[j])
    if (is.null(x) || !nrow(x)) return(NULL)
    cbind(data.frame(platform = pf, classification = ids[j], panel = if (single) "A" else LETTERS[offset + j],
                     stringsAsFactors = FALSE), x)
  })
  d <- do.call(rbind, parts)
  full <- paste0(pf, ": ", title)
  if (is.null(d)) return(.fig_row(sp, full, "skipped", paste(sp$empty_reason %||% "no data for", pf), pf))
  rownames(d) <- NULL
  n <- if (single) 1 else length(ids)
  sz <- .fig_size(n) * c(1, sp$height %||% 1)
  ctx <- c(ctx0, list(all = d, legend_ncol = max(1, floor(sz[1] / 2.0))))
  wrap <- function(x, w_in) paste(strwrap(x, width = floor(9 * w_in)), collapse = "
")   # titles wrap to the width
  if (single) {
    fig <- sp$plot(d, ctx) + ggplot2::ggtitle(wrap(full, sz[1]))
  } else {
    plots <- lapply(ids, function(id) {
      di <- d[d$classification == id, , drop = FALSE]
      pl <- if (nrow(di)) sp$plot(di, ctx) else .empty_panel()
      pl + ggplot2::ggtitle(wrap(.panel_title(ctx$cfg, id), .fig_size(1)[1]))
    })
    fig <- .assemble(plots, wrap(full, sz[1]), LETTERS[offset + seq_along(ids)])
  }
  png <- paste0(stem, ".png"); csv <- paste0(stem, "_data.csv")
  ggplot2::ggsave(file.path(dir, png), fig, width = sz[1], height = sz[2], dpi = 300, bg = "white")
  utils::write.csv(d, file.path(dir, csv), row.names = FALSE)
  .fig_row(sp, full, "written", "", pf, png, csv, .fig_caption(sp, d, ctx$labs, ctx$cfg))
}

#' Draw the report figures
#'
#' Writes one PNG (300 dpi) and one `_data.csv` per figure, per platform, `palette.csv` and the index `figures.csv`.
#' A figure that does not apply to the project is listed as skipped, with the reason.
#'
#' @param project A `cs_project` after [cs_summary()]. Without `dir`, it needs the `out_dir` that [cs_run()] sets.
#' @param dir Output folder; defaults to `<project$out_dir>/figures`.
#' @param stage Figure stages to draw (1, 2 or both).
#' @param verify Check the figure data against the written tables (needs a [cs_run()] output folder; uses the
#'   Python set-up of [cs_verify()]).
#' @return Index of the figures (one row per figure, with its status and caption), invisibly; also written as
#'   `figures.csv`.
#' @export
cs_figures <- function(project, dir = NULL, stage = 1:2, verify = TRUE) {
  .need(project, "summary", "cs_figures", "cs_summary")
  if (is.null(dir)) {
    if (is.null(project$out_dir)) stop("cs_figures: give 'dir' (this project has no output folder; cs_run() sets one)", call. = FALSE)
    dir <- file.path(project$out_dir, "figures")
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  cfg <- project$config; labs <- .cs_labels(cfg)
  pal <- cs_palette(project)
  utils::write.csv(pal, file.path(dir, "palette.csv"), row.names = FALSE)
  ctx0 <- list(pal = pal, groups = .group_colours(cfg), labs = labs, cfg = cfg)
  ids_all <- intersect(names(cfg$classifications), names(project$summary))
  plat <- vapply(cfg$classifications[ids_all], function(x) as.character(x$platform), "")
  rows <- list()
  for (sp in Filter(function(s) s$stage %in% stage, .cs_figure_specs())) {
    title <- .fill_labels(sp$title, labs)
    why <- if (is.null(sp$applies)) NULL else sp$applies(project)
    if (!is.null(why)) { rows[[length(rows) + 1]] <- .fig_row(sp, title, "skipped", why); next }
    if (isTRUE(sp$project_level)) { rows[[length(rows) + 1]] <- .draw_project(sp, project, title, dir, ctx0); next }
    for (pf in unique(plat)) {
      ids <- ids_all[plat == pf]
      chunks <- if (isTRUE(sp$single_panel)) list(ids) else .panel_chunks(ids)
      for (k in seq_along(chunks)) {
        stem <- sprintf("%s_%s_%s%s", sp$id, sp$name, .safe_name(pf), if (k > 1) paste0("_p", k) else "")
        rows[[length(rows) + 1]] <- .draw_one(sp, project, chunks[[k]], pf, k, stem, title, dir, ctx0)
      }
    }
  }
  index <- do.call(rbind, rows)
  rownames(index) <- NULL
  utils::write.csv(index, file.path(dir, "figures.csv"), row.names = FALSE)
  if (verify) .verify_figures(project, dir)
  invisible(index)
}

# Runs inst/verify/verify_figures.py on a cs_run output folder; one line goes to run_log.txt
.verify_figures <- function(project, dir) {
  out <- project$out_dir
  if (is.null(out) || !file.exists(file.path(out, "filter_steps.csv"))) {
    message("cs_figures: figure check skipped (no cs_run output folder)")
    return(invisible(NULL))
  }
  parts <- .verify_cmd(project$config)
  script <- system.file("verify", "verify_figures.py", package = "contamscope", mustWork = TRUE)
  res <- file.path(dir, "verify_figures.csv")
  if (file.exists(res)) file.remove(res)
  log <- tryCatch(
    suppressWarnings(system2(parts[1], c(parts[-1], shQuote(script), shQuote(out), shQuote(dir)), stdout = TRUE, stderr = TRUE)),
    error = function(e) conditionMessage(e))
  writeLines(log, file.path(dir, "verify_figures_log.txt"))
  ok <- FALSE
  if (!file.exists(res)) {
    line <- "figure check: did not run (see figures/verify_figures_log.txt)"
  } else {
    v <- utils::read.csv(res, stringsAsFactors = FALSE)
    v$pass <- as.logical(v$pass)
    ok <- all(v$pass)
    line <- paste0(sprintf("figure check: %d of %d checks passed", sum(v$pass), nrow(v)),
                   if (!ok) paste0("; failed: ", paste(v$id[!v$pass], collapse = "; ")) else "")
  }
  cat(line, "\n", sep = "", file = file.path(out, "run_log.txt"), append = TRUE)
  if (ok) message("cs_figures: ", line) else warning("cs_figures: ", line, call. = FALSE)
  invisible(line)
}
