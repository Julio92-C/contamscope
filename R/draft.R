# cs_draft_source: the report skeleton for contamscope-draft (spec 2026-10-14-report-draft-design.md)

.PH <- "\u00ab\u2026\u00bb"   # «…», a decision or text still to write

#' Write the report skeleton
#'
#' Writes `draft_source.md` for the `contamscope-draft` tool (in `inst/report`), with findings as `{{id}}` tokens and
#' placeholders marked with guillemets for text still to write. The figures index written by [cs_figures()] must
#' exist.
#'
#' @param project A `cs_project` after [cs_run()].
#' @param dir Output folder.
#' @param figures Folder holding the figures from [cs_figures()] (and its `figures.csv`).
#' @param overwrite Replace an existing `draft_source.md` (it may have been edited); otherwise the function stops.
#' @return Path of `draft_source.md`, invisibly.
#' @export
cs_draft_source <- function(project, dir, figures = file.path(dir, "figures"), overwrite = FALSE) {
  out <- file.path(dir, "draft_source.md")
  if (file.exists(out) && !overwrite)
    stop("cs_draft_source: ", out, " exists and may have been edited; use overwrite = TRUE to replace it")
  index_file <- file.path(figures, "figures.csv")
  if (!file.exists(index_file)) stop("cs_draft_source: no figures index at ", index_file, "; run cs_figures first")
  idx <- utils::read.csv(index_file, stringsAsFactors = FALSE, colClasses = c(id = "character"))
  idx$platform[is.na(idx$platform)] <- ""
  idx$part <- .figure_part(idx$file)
  cfg <- project$config; L <- .cs_labels(cfg); G <- as.character(unlist(cfg$groups))
  ids <- vapply(cs_findings(project), `[[`, "", "id")
  has <- function(id) id %in% ids
  tk <- function(id, fmt = NULL) paste0("{{", id, if (!is.null(fmt)) paste0(":", fmt), "}}")
  ph <- function(what) paste0(.PH, " ", what)
  pf_of <- function(i) as.character(cfg$classifications[[i]]$platform)
  cls <- names(cfg$classifications)[names(cfg$classifications) %in% names(project$summary)]
  pfs <- unique(vapply(cls, pf_of, ""))
  principal <- vapply(pfs, function(p) cls[vapply(cls, pf_of, "") == p][1], "")

  placed <- character()
  x <- character()
  put <- function(...) x <<- c(x, paste0(...), "")
  # every file of a figure (a platform with more than 4 classifications has parts _p2, _p3, ...)
  fig <- function(id, platform = "") {
    r <- idx[idx$id == id & idx$platform == platform, , drop = FALSE]
    if (!nrow(r)) r <- idx[idx$id == id & idx$platform == "" & idx$status != "written", , drop = FALSE]   # skipped for every platform
    if (!nrow(r) || paste(id, r$platform[1]) %in% placed) return(invisible())
    placed <<- c(placed, paste(id, r$platform[1]))
    for (k in seq_len(nrow(r))) {
      if (r$status[k] == "written") put("![", id, if (nzchar(platform)) paste0(" ", platform), if (r$part[k] > 1) paste0(" #", r$part[k]), "]")
      else put("<!-- Figure ", id, if (nzchar(platform)) paste0(" (", platform, ")"), " not drawn: ", r$reason[k], " -->")
    }
  }
  group_lines <- function(id) {
    for (g in G) {
      if (!has(sprintf("%s|%s|libraries", id, g))) next
      top <- if (has(sprintf("%s|%s|top_genus", id, g)))
        sprintf("; top genus %s (%s%%)", tk(sprintf("%s|%s|top_genus", id, g)), tk(sprintf("%s|%s|top_genus_pct", id, g), ".1f")) else ""
      unit <- if (identical(attr(project$filtered[[id]]$raw_all, "units"), "relative")) "parts per million" else "reads"
      x <<- c(x, sprintf("- %s: libraries %s, median %s %s, %s genera%s.", g, tk(sprintf("%s|%s|libraries", id, g)),
                         tk(sprintf("%s|%s|median_reads", id, g)), unit, tk(sprintf("%s|%s|genera", id, g)), top))
    }
    x <<- c(x, "")
  }

  rep <- cfg$report %||% list()
  authors <- as.character(unlist(rep$authors))
  x <- c("---", paste0("title: ", jsonlite::toJSON(rep$title %||% paste("Taxonomy and contaminant assessment:", cfg$project), auto_unbox = TRUE)),
         paste0("authors: ", if (length(authors)) jsonlite::toJSON(authors) else paste0("[\"", .PH, "\"]")),
         "findings: findings.json",
         paste0("figures: ", gsub("\\\\", "/", .rel_path(index_file, dir))), "---", "")
  put("<!-- Draft source written by cs_draft_source. Every number is a {{finding}} token; ", .PH,
      " marks text or decisions to write. Build with: contamscope-draft draft_source.md -->")

  put("# Abstract")
  put("**Question.** ", ph("the question this assessment answers."))
  put("**What was done.** ", ph("platforms, classifiers, references and the contaminant assessment, in two sentences."))
  put("**Findings.** ", ph("the robust findings, with their numbers."))
  put("**Overall.** ", ph("what can and cannot be concluded."))
  put("## Take-home messages")
  put("The points a reader should keep.")
  put("- ", ph("first message."), "\n- ", ph("second message."), "\n- ", ph("third message."))

  put("# Decisions")
  put("The choices this report asks the readers to confirm.")
  put("Table: Decisions\n| Decision | Proposed | Agreed |\n|---|---|---|\n",
      "| Reference database | ", .PH, " | ", .PH, " |\n",
      "| Filter thresholds | ", .PH, " | ", .PH, " |\n",
      "| Contaminant removal strategy | ", .PH, " | ", .PH, " |\n",
      "| Classification carried forward | ", .PH, " | ", .PH, " |")

  put("# Aim")
  put("This report describes the taxa found in the ", L$samples, " and their ", L$controls, ", what was removed as ",
      "contamination, and which findings hold across platforms, classifiers and references. ", ph("the study aim."))
  put("[red] Paragraphs in red, starting *Biological interpretation*, are exploratory: they suggest what a finding ",
      "could mean biologically and are not conclusions.")

  put("# Data and methods")
  put("How the libraries were sequenced, classified and filtered, and how the numbers were checked.")
  put("## Cohort")
  put("The ", L$samples, " per group, as classified by ", .panel_title(cfg, principal[1]), " (", pfs[1], "). ",
      ph(paste0("sampling, patients and procedural ", L$controls, ".")))
  group_lines(principal[1])
  put("## Sequencing, classifiers and references")
  put("Each platform was classified with each classifier and reference listed below.")
  for (p in pfs) x <- c(x, sprintf("- %s: %s.", p, paste(vapply(cls[vapply(cls, pf_of, "") == p], function(i) .panel_title(cfg, i), ""), collapse = "; ")))
  x <- c(x, "")
  put("## Contaminant assessment")
  put("Reads in genera flagged as contaminants by decontam were removed per classification. ",
      ph("why this method and threshold."))
  for (i in cls) {
    m <- sprintf("config|decontam|%s|method", i); t <- sprintf("config|decontam|%s|threshold", i)
    thr <- .decontam_cfg(cfg, i)$threshold
    method <- project$filtered[[i]]$method
    # the flagged count at the configured threshold (same id format as cs_findings); none for precomputed/none
    hit <- if (is.null(thr) || method %in% c("precomputed", "none")) character() else
      sprintf("decontam|%s|%s|genus|%s|flagged", i, method, thr)
    x <- c(x, sprintf("- %s (%s): %s%s%s.", .panel_title(cfg, i), pf_of(i), tk(m),
                      if (has(t) && !method %in% c("precomputed", "none")) paste0(", threshold ", tk(t)) else "",
                      if (length(hit) && has(hit)) sprintf("; genera flagged: %s", tk(hit)) else ""))
  }
  x <- c(x, "")
  put("## Summary measures")
  put("Mean relative abundance: the mean, over the ", L$samples, " of a group, of each genus's share of the library's reads. ",
      "Prevalence: the share of libraries with reads in the genus. A library carries a high load of a genus when the ",
      "genus has more than ", tk("config|high_load", ".0%"), " of its reads. A genus is enriched over the ", L$controls,
      " when its group mean is at least ", tk("config|enrichment_fold"), " times its mean in the ", L$controls, ".")
  put("## Verification")
  put("Every number in this report is read from the run's findings, and the main tables were re-computed by an ",
      "independent script; the draft log lists which numbers that check covered.")

  for (k in seq_along(pfs)) {
    p <- pfs[k]; id <- principal[k]
    if (k == 1) {
      put("# Principal platform: ", p)
      put("Results for ", p, ", classified by ", .panel_title(cfg, id), " unless a figure shows all classifications.")
      put("## Data quality")
      put("How many reads each filter step removed, and whether the libraries were sequenced deeply enough.")
      st <- ids[startsWith(ids, sprintf("%s|steps|", id))]
      for (s in st) x <- c(x, sprintf("- %s: %s%%.", sub("\\|pct$", "", sub(sprintf("^%s\\|steps\\|", id), "", s)), tk(s, ".1f")))
      x <- c(x, "")
      fig("01", p); fig("04", p)
      put("## Composition")
      put("The ", L$controls, " and the ", L$samples, ", group by group.")
      fig("02", p); fig("03", p)
      group_lines(id)
      fig("05", p)
      put("*Biological interpretation.* ", ph("what the dominant genera suggest."))
      put("## Beneath the dominant genera")
      put("Genera ranked below the top ", tk("config|top_n"), " of each group; those enriched over the ", L$controls, " are in bold.")
      fig("08", p)
      put("## Continuum")
      put(if (has(sprintf("%s|core", id))) paste0(tk(sprintf("%s|core", id)), " genera are found in every group") else ph("the core genera"),
          if (has(sprintf("%s|shared_all_but_last", id))) paste0("; ", tk(sprintf("%s|shared_all_but_last", id)), " are shared by every group except the last") else "",
          ".")
      fig("06", p); fig("07", p)
      put("## Comparisons")
      put("Genera shared between groups, and the configured comparisons. ", ph("what differs."))
      fig("09", p); fig("10", p)
      put("## Classifier and reference")
      put("How much of each library's reads sit in genera that both references find. ", ph("which reference to carry forward."))
      fig("13", p)
    } else {
      put("# Complementary platform: ", p)
      put("What ", p, " adds to the principal platform, classified by ", .panel_title(cfg, id), ".")
      group_lines(id)
      fig("05", p); fig("11", p)
      put("*Biological interpretation.* ", ph("what the species add."))
    }
  }

  put("# Synthesis")
  put("Which findings hold across references and platforms.")
  fig("12")
  gr <- ids[startsWith(ids, "robust|")]
  if (length(gr)) {
    put("Each statement below was tested in every classification:")
    grid <- project$robust$grid
    lab <- vapply(sub("^robust\\|", "", gr), function(s) .statement_text(grid[match(s, grid$statement), ], G[1], tk, s), "")
    x <- c(x, sprintf("- %s: %s.", lab, vapply(gr, tk, "")), "")
  }
  put("**Classification carried forward.** ", ph("which classification, and why."))

  put("# Conclusions")
  put(ph("the conclusions, the limitations, and the next steps."))
  put("## Decision log")
  put("Decisions taken during the assessment, with their dates.")
  put("Table: Decision log\n| Date | Decision | Reason |\n|---|---|---|\n| ", .PH, " | ", .PH, " | ", .PH, " |")
  put("# References")
  put(ph("references."))

  rest <- idx[!paste(idx$id, idx$platform) %in% placed & idx$status == "written", , drop = FALSE]
  if (nrow(rest)) {
    put("# Supplementary material")
    put("Figures not shown in the main text.")
    for (i in seq_len(nrow(rest))) fig(rest$id[i], rest$platform[i])
  }
  writeLines(enc2utf8(x), con <- file(out, open = "w", encoding = "UTF-8")); close(con)
  invisible(out)
}

# a robustness statement (robust.R's .statements) with its settings as tokens and the genus in italics
.statement_text <- function(r, ref, tk, fallback) {
  if (!nrow(r) || is.na(r$type)) return(fallback)
  gn <- paste0("*", r$genus, "*")
  switch(r$type,
         top = sprintf("%s among the top %s genera of %s", gn, tk("config|top_n"), ref),
         dominance = sprintf("%s more dominated by its top %s genera than any other group", r$group, tk("config|top_n")),
         fold = sprintf("%s at least %sx higher in %s than in %s", gn, tk("config|fold_change"), r$group, ref),
         subset = sprintf("more %s than %s patients average > %s %s", r$group, ref, tk("config|high_load", ".0%"), gn),
         fallback)
}

# part of a figure from its file name: _p2 -> 2, otherwise 1
.figure_part <- function(file) {
  p <- suppressWarnings(as.integer(sub("^.*_p(\\d+)\\.png$", "\\1", file)))
  ifelse(is.na(p) | !grepl("_p\\d+\\.png$", file), 1L, p)
}

# path of `path` relative to directory `dir` (both existing)
.rel_path <- function(path, dir) {
  a <- strsplit(normalizePath(path, "/"), "/")[[1]]; b <- strsplit(normalizePath(dir, "/"), "/")[[1]]
  n <- 0; while (n < min(length(a), length(b)) && identical(a[n + 1], b[n + 1])) n <- n + 1
  if (n == 0) return(normalizePath(path, "/"))
  paste(c(rep("..", length(b) - n), a[-seq_len(n)]), collapse = "/")
}
