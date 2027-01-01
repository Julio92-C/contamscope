.cs_defaults <- function() list(
  columns = list(), groups = character(0), comparisons = list(), variables = character(0), site = NULL,
  # the column the variance screen's permutations respect; "patient" unless a project clusters on
  # something finer (e.g. patient within batch, as this cohort's other statistics do)
  cluster = "patient",
  filter = list(min_reads_taxon = 10, min_lib_reads = 70, remove_genera = character(0),
                remove_species = character(0),
                decontam = list(method = "auto", threshold = 0.1, levels = "genus", libraries = "groups",
                                unit = "library", batch = FALSE, batch_combine = "minimum"),
                scrub = list(enabled = FALSE, batch = FALSE)),
  enrichment_fold = 5, top_n = 10, high_load = 0.1, fold_change = 2, seed = 1,
  # species figures: reads the classifier left above species rank shown as 'unassigned' (show), or left
  # out so that the shares are of the reads assigned to a species (drop)
  species_unassigned = "show",
  out_dir = "results/contamscope", verify = list(),
  labels = list(sample = "sample", samples = "samples", control = "control", controls = "controls"),
  palette = list(), group_colours = list())

.COMPARISON_KEYS <- c("id", "column", "levels", "subset_group", "matched_normal")
.DECONTAM_METHODS <- c("auto", "prevalence", "combined", "precomputed", "none")
# Which column the prevalence test counts: one per library, or one per patient. Both are always
# reported; this picks the one the removal follows.
.DECONTAM_UNITS <- c("library", "patient")
# With batch: true each processing batch is scored against its own controls (decontam's batch argument),
# and the per-batch p-values are joined: minimum (decontam's default: a taxon flagged in any one batch),
# product, or fisher.
.BATCH_COMBINE <- c("minimum", "product", "fisher")
# asv scores the table's own rows (ASVs for ampliseq, whatever the rows are for other adapters), so a
# contaminant variant can be removed without its genus; genus and species score the summed ranks.
.DECONTAM_LEVELS <- c("asv", "genus", "species")

# SCRuB (Austin et al. 2023) after decontam: removes the share of each sample's reads it attributes to the
# controls' profile, taxon by taxon. With batch: true each batch is SCRuBbed against its own controls.
.SCRUB_KEYS <- c("enabled", "batch")
.scrub_cfg <- function(cfg) {
  sc <- cfg$filter$scrub %||% list()
  bad <- setdiff(names(sc), .SCRUB_KEYS)
  if (length(bad)) stop("cs_config: unknown scrub key(s) ", paste0("'", bad, "'", collapse = ", "),
                        " (allowed: ", paste(.SCRUB_KEYS, collapse = ", "), ")")
  for (k in .SCRUB_KEYS) {
    v <- sc[[k]] %||% FALSE
    if (!is.logical(v) || length(v) != 1 || is.na(v)) stop("cs_config: scrub ", k, " must be true or false")
    sc[[k]] <- v
  }
  sc
}

# Every key a configuration may hold, by section. A key outside these stops cs_config: a misspelled setting would
# otherwise be ignored and the default used. SCRuB, comparisons and labels have their own checks.
.CONFIG_KEYS <- list(
  top = c("project", "sample_sheet", "columns", "groups", "comparisons", "variables", "site", "cluster",
          "classifications", "filter", "enrichment_fold", "top_n", "high_load", "fold_change", "species_unassigned",
          "seed", "out_dir", "verify", "labels", "palette", "group_colours", "report"),
  columns = c("sample_code", "group", "is_control", "patient", "batch", "run", "control_type", "dna_conc", "site"),
  site = "proximal",
  filter = c("min_reads_taxon", "min_lib_reads", "remove_genera", "remove_species", "decontam", "scrub"),
  decontam = c("method", "threshold", "levels", "libraries", "unit", "batch", "batch_combine"),
  verify = c("python", "required"),
  report = c("title", "authors"),
  classification = c("id", "platform", "adapter", "path", "classifier", "reference", "decontam", "lineage", "taxonomy",
                     "asv_table", "decontaminated", "pattern", "sample_regex", "profiler"))

# Stops with every unknown key and every unknown adapter of the configuration as written in the file
.check_keys <- function(raw) {
  errs <- character(0)
  chk <- function(x, section, where) {
    bad <- setdiff(names(x), c(.CONFIG_KEYS[[section]], ""))
    if (length(bad)) errs <<- c(errs, sprintf("%s: unknown key(s) %s (allowed: %s)", where,
      paste0("'", bad, "'", collapse = ", "), paste(.CONFIG_KEYS[[section]], collapse = ", ")))
  }
  chk(raw, "top", "top level")
  for (s in c("columns", "site", "filter", "verify", "report")) chk(raw[[s]], s, s)
  if (is.list(raw[["filter"]])) chk(raw[["filter"]][["decontam"]], "decontam", "filter$decontam")
  for (x in raw[["classifications"]]) if (is.list(x)) {
    id <- as.character(x[["id"]] %||% "?")
    chk(x, "classification", sprintf("classification '%s'", id))
    chk(x[["decontam"]], "decontam", sprintf("classification '%s' decontam", id))
    ad <- x[["adapter"]]
    if (!is.null(ad) && !ad %in% names(cs_adapters()))
      errs <- c(errs, sprintf("unknown adapter '%s' for %s (known: %s)", ad, id, paste(names(cs_adapters()), collapse = ", ")))
  }
  if (length(errs)) stop("cs_config found problems:\n- ", paste(errs, collapse = "\n- "), call. = FALSE)
}

.LABEL_KEYS <- c("sample", "samples", "control", "controls")

.is_colour <- function(x) is.character(x) && length(x) == 1 && grepl("^#[0-9A-Fa-f]{6}$", x)

# Figure settings: labels (the words used for samples and controls), pinned taxon colours, group colours
.check_figure_cfg <- function(cfg) {
  bad <- setdiff(names(cfg$labels), .LABEL_KEYS)
  if (length(bad)) stop("cs_config: unknown labels key(s) ", paste0("'", bad, "'", collapse = ", "),
                        " (allowed: ", paste(.LABEL_KEYS, collapse = ", "), ")")
  for (k in .LABEL_KEYS) {
    v <- cfg$labels[[k]]
    if (!is.character(v) || length(v) != 1 || is.na(v) || !nzchar(v)) stop("cs_config: labels$", k, " must be one non-empty text")
  }
  for (nm in c("palette", "group_colours")) {
    x <- cfg[[nm]]
    if (!length(x)) next
    if (is.null(names(x)) || any(!nzchar(names(x))))
      stop("cs_config: ", nm, " must map names to colours, e.g. {Streptococcus: \"#1F77B4\"}")
    badc <- names(x)[!vapply(x, .is_colour, logical(1))]
    if (length(badc)) stop("cs_config: ", nm, " colour(s) not in #RRGGBB form for ", paste(badc, collapse = ", "),
                           " (quote them in YAML: \"#1F77B4\")")
  }
  badg <- setdiff(names(cfg$group_colours), cfg$groups)
  if (length(badg)) stop("cs_config: group_colours name(s) not in groups: ", paste(badg, collapse = ", "))
  invisible(cfg)
}

#' Read and validate a contamscope configuration
#'
#' Reads the YAML file, fills defaults and stops with a message naming the problem for any invalid setting
#' (groups, classifications, filter, decontam, SCRuB, figure options, colours). A key it does not know, such as a
#' misspelled setting, also stops it; unknown keys and unknown adapters are all listed in one error.
#'
#' @param path Path to `contamscope.yml`.
#' @return The configuration as a list, with `base_dir` (the file's folder, against which relative paths resolve)
#'   and `config_md5`.
#' @seealso [cs_init()] writes a commented template.
#' @export
cs_config <- function(path) {
  if (!file.exists(path)) stop("cs_config: config file not found: ", path)
  raw <- yaml::read_yaml(path)
  .check_keys(raw)
  miss <- setdiff(c("project", "sample_sheet", "groups", "classifications"), names(raw))
  if (length(miss)) stop("cs_config: missing required field(s): ", paste(miss, collapse = ", "))
  cfg <- utils::modifyList(.cs_defaults(), raw)
  if (!is.null(raw$comparisons)) cfg$comparisons <- raw$comparisons   # modifyList drops unnamed (list-of-lists) values
  for (k in c("sample_code", "group", "is_control"))
    if (is.null(cfg$columns[[k]])) stop("cs_config: columns$", k, " is required")
  cfg$groups <- as.character(unlist(cfg$groups))
  for (cp in cfg$comparisons) {
    if (!is.list(cp) || is.null(names(cp)))
      stop("cs_config: each entry under comparisons must be a list with id, column and levels")
    bad <- setdiff(names(cp), .COMPARISON_KEYS)
    if (length(bad)) stop("cs_config: comparison '", cp$id %||% "?", "' has unknown key(s) ", paste0("'", bad, "'", collapse = ", "),
                          " (allowed: ", paste(.COMPARISON_KEYS, collapse = ", "), ")")
  }
  if (length(cfg$groups) < 2) stop("cs_config: at least two groups are needed")
  if (!identical(length(cfg$species_unassigned), 1L) || !cfg$species_unassigned %in% c("show", "drop"))
    stop("cs_config: species_unassigned must be 'show' or 'drop'")
  rq <- cfg$verify$required %||% FALSE
  if (!is.logical(rq) || length(rq) != 1 || is.na(rq)) stop("cs_config: verify$required must be true or false")
  .check_figure_cfg(cfg)
  ids <- vapply(cfg$classifications, function(x) as.character(x$id %||% ""), "")
  if (any(!nzchar(ids))) stop("cs_config: every classification needs an 'id'")
  if (anyDuplicated(ids)) stop("cs_config: duplicated classification id(s): ", paste(unique(ids[duplicated(ids)]), collapse = ", "))
  cfg$classifications <- lapply(cfg$classifications, function(x) {
    for (k in c("platform", "adapter", "path"))
      if (is.null(x[[k]])) stop("cs_config: classification '", x$id, "' needs '", k, "'")
    x$classifier <- x$classifier %||% NA_character_
    x$reference <- x$reference %||% NA_character_
    x
  })
  names(cfg$classifications) <- ids
  cfg$base_dir <- dirname(normalizePath(path, winslash = "/"))
  cfg$config_md5 <- unname(tools::md5sum(path))
  for (id in ids) .decontam_cfg(cfg, id)          # validates every method
  cfg$filter$scrub <- .scrub_cfg(cfg)
  cfg
}

#' Resolve a path from the configuration
#'
#' @param cfg A configuration from [cs_config()].
#' @param p A path; absolute paths (drive letter, leading `/`, `~` or `\`) are returned unchanged, relative ones
#'   are taken from `cfg$base_dir`.
#' @return The resolved path.
#' @export
cs_path <- function(cfg, p) {
  if (grepl("^([A-Za-z]:|/|~|\\\\)", p)) p else file.path(cfg$base_dir, p)
}

.decontam_cfg <- function(cfg, id) {
  d <- utils::modifyList(cfg$filter$decontam, cfg$classifications[[id]][["decontam"]] %||% list())
  if (is.null(d$method) || length(d$method) != 1 || is.na(d$method) || !nzchar(d$method))
    stop("cs_config: decontam method for ", id, " is missing or empty (use one of ", paste(.DECONTAM_METHODS, collapse = ", "), ")")
  if (!d$method %in% .DECONTAM_METHODS)
    stop("cs_config: decontam method '", d$method, "' for ", id, " is not one of ", paste(.DECONTAM_METHODS, collapse = ", "))
  d$levels <- as.character(unlist(d$levels))
  bad <- setdiff(d$levels, .DECONTAM_LEVELS)
  if (length(bad))
    stop("cs_config: decontam level ", paste0("'", bad, "'", collapse = ", "), " for ", id,
         " is not supported; use asv, genus and/or species")
  if (!length(d$levels)) stop("cs_config: decontam levels for ", id, " are empty; use asv, genus and/or species")
  d$unit <- as.character(d$unit %||% "library")
  if (length(d$unit) != 1 || !d$unit %in% .DECONTAM_UNITS)
    stop("cs_config: decontam unit '", paste(d$unit, collapse = ", "), "' for ", id,
         " is not one of ", paste(.DECONTAM_UNITS, collapse = ", "))
  d$batch <- d$batch %||% FALSE
  if (!is.logical(d$batch) || length(d$batch) != 1 || is.na(d$batch))
    stop("cs_config: decontam batch for ", id, " must be true or false")
  d$batch_combine <- as.character(d$batch_combine %||% "minimum")
  if (length(d$batch_combine) != 1 || !d$batch_combine %in% .BATCH_COMBINE)
    stop("cs_config: decontam batch_combine '", paste(d$batch_combine, collapse = ", "), "' for ", id,
         " is not one of ", paste(.BATCH_COMBINE, collapse = ", "))
  d
}

#' Write a template configuration
#'
#' Copies the package's commented `contamscope.yml` into `dir`.
#'
#' @param dir Existing folder to write into.
#' @param overwrite Replace an existing `contamscope.yml`; otherwise an existing file is an error.
#' @return The path written, invisibly.
#' @export
#' @examples
#' d <- tempfile(); dir.create(d)
#' cs_init(d)
cs_init <- function(dir = ".", overwrite = FALSE) {
  dest <- file.path(dir, "contamscope.yml")
  if (!dir.exists(dir)) stop("cs_init: folder not found: ", dir)
  if (file.exists(dest) && !overwrite) stop("cs_init: ", dest, " exists (use overwrite = TRUE)")
  ok <- file.copy(system.file("config", "contamscope.yml", package = "contamscope", mustWork = TRUE), dest, overwrite = TRUE)
  if (!ok) stop("cs_init: could not write ", dest)
  invisible(dest)
}
