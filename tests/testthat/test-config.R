write_cfg <- function(x) { p <- tempfile(fileext = ".yml"); yaml::write_yaml(x, p); p }
base_cfg <- function() list(project = "p", sample_sheet = "s.tsv", groups = c("A", "B"),
  columns = list(sample_code = "code", group = "grp", is_control = "ctrl"),
  classifications = list(list(id = "c1", platform = "P1", adapter = "generic_tsv", path = "c1.tsv")))

test_that("cs_config fills defaults and names classifications", {
  cfg <- cs_config(write_cfg(base_cfg()))
  expect_equal(cfg$filter$min_reads_taxon, 10)
  expect_equal(cfg$filter$decontam$method, "auto")
  expect_equal(names(cfg$classifications), "c1")
  expect_true(dir.exists(cfg$base_dir))
  expect_equal(cs_path(cfg, "x.tsv"), file.path(cfg$base_dir, "x.tsv"))
  expect_equal(cs_path(cfg, "C:/abs/x.tsv"), "C:/abs/x.tsv")
})

test_that("cs_config stops on missing or duplicated fields", {
  x <- base_cfg(); x$groups <- NULL
  expect_error(cs_config(write_cfg(x)), "groups")
  x <- base_cfg(); x$columns$is_control <- NULL
  expect_error(cs_config(write_cfg(x)), "is_control")
  x <- base_cfg(); x$classifications <- rep(x$classifications, 2)
  expect_error(cs_config(write_cfg(x)), "duplicated")
  x <- base_cfg(); x$filter <- list(decontam = list(method = "magic"))
  expect_error(cs_config(write_cfg(x)), "method")
})

test_that("a classification can override the decontam settings", {
  x <- base_cfg(); x$classifications[[1]]$decontam <- list(method = "precomputed")
  cfg <- cs_config(write_cfg(x))
  expect_equal(.decontam_cfg(cfg, "c1")$method, "precomputed")
  expect_equal(.decontam_cfg(cfg, "c1")$threshold, 0.1)
})

test_that("cs_init writes the template and refuses to overwrite", {
  d <- tempfile(); dir.create(d)
  p <- cs_init(d)
  expect_true(file.exists(p))
  expect_no_error(yaml::read_yaml(p))
  expect_error(cs_init(d), "exists")
})

test_that("cs_init fails clearly when target directory does not exist", {
  expect_error(cs_init(file.path(tempdir(), "no_such_dir_xyz")), "not found|could not write")
})

test_that("classification with decontaminated option loads correctly", {
  x <- base_cfg()
  x$classifications[[1]]$decontaminated <- TRUE
  cfg <- cs_config(write_cfg(x))
  expect_equal(.decontam_cfg(cfg, "c1")$method, "auto")
})

test_that("a comparisons list of several entries survives cs_config", {
  x <- base_cfg()
  x$comparisons <- list(list(id = "a", column = "col_a", levels = list("u", "v")),
                        list(id = "b", column = "col_b", levels = list("x", "y")))
  cfg <- cs_config(write_cfg(x))
  expect_length(cfg$comparisons, 2)
  expect_equal(vapply(cfg$comparisons, function(z) z$id, ""), c("a", "b"))
})

test_that("decontam levels outside the seven ranks and an empty method stop with a named message", {
  x <- base_cfg(); x$filter <- list(decontam = list(levels = list("genus", "genera")))
  expect_error(cs_config(write_cfg(x)), "level.*'genera'")
  x <- base_cfg(); x$filter <- list(decontam = list(method = ""))
  expect_error(cs_config(write_cfg(x)), "decontam method.*c1.*missing or empty")
  x <- base_cfg(); x$classifications[[1]]$decontam <- list(method = NULL)
  p <- write_cfg(x)
  writeLines(sub("method: ~", "method:", readLines(p)), p)
  expect_error(cs_config(p), "decontam method.*c1.*missing or empty")
})

test_that("an unknown key in a comparison stops and names the key", {
  x <- base_cfg()
  x$comparisons <- list(list(id = "a", column = "col_a", levels = list("u", "v"), subset = list(group = "B")))
  expect_error(cs_config(write_cfg(x)), "comparison 'a'.*'subset'")
})

test_that("the shipped template is a valid configuration", {
  cfg <- cs_config(system.file("config", "contamscope.yml", package = "contamscope", mustWork = TRUE))
  expect_equal(cfg$groups, c("Normal", "Low Grade", "High Grade", "Cancer"))
  expect_equal(names(cfg$classifications), "V3V4_dada2_ref1")
  expect_equal(.decontam_cfg(cfg, "V3V4_dada2_ref1")$levels, "genus")
})

test_that("decontam levels other than asv, genus and species stop naming the level", {
  x <- base_cfg(); x$filter <- list(decontam = list(levels = list("family")))
  expect_error(cs_config(write_cfg(x)), "level 'family' for c1 is not supported; use asv, genus and/or species")
  x <- base_cfg(); x$filter <- list(decontam = list(levels = list("genus", "species")))
  expect_equal(cs_config(write_cfg(x))$filter$decontam$levels, c("genus", "species"))
})

test_that("each comparisons entry must be a list with id, column and levels", {
  x <- base_cfg(); x$comparisons <- list(id = "a", column = "x")
  expect_error(cs_config(write_cfg(x)), "each entry under comparisons must be a list with id, column and levels")
  x <- base_cfg(); x$comparisons <- list("a", "b")
  expect_error(cs_config(write_cfg(x)), "each entry under comparisons must be a list with id, column and levels")
})

test_that("cs_config fills figure defaults and merges partial labels", {
  cfg <- cs_config(write_cfg(base_cfg()))
  expect_equal(cfg$labels, list(sample = "sample", samples = "samples", control = "control", controls = "controls"))
  expect_equal(length(cfg$palette), 0)
  expect_equal(length(cfg$group_colours), 0)
  x <- base_cfg(); x$labels <- list(sample = "BAL")
  cfg2 <- cs_config(write_cfg(x))
  expect_equal(cfg2$labels$sample, "BAL")
  expect_equal(cfg2$labels$controls, "controls")
})

test_that("cs_config rejects bad figure settings", {
  x <- base_cfg(); x$labels <- list(specimen = "BAL")
  expect_error(cs_config(write_cfg(x)), "unknown labels key.*specimen")
  x <- base_cfg(); x$palette <- list(Streptococcus = "blue")
  expect_error(cs_config(write_cfg(x)), "#RRGGBB.*Streptococcus")
  x <- base_cfg(); x$group_colours <- list(Z = "#112233")
  expect_error(cs_config(write_cfg(x)), "group_colours.*Z")
  x <- base_cfg(); x$labels <- list(sample = "")
  expect_error(cs_config(write_cfg(x)), "labels\\$sample")
  x <- base_cfg(); x$palette <- list(Streptococcus = "#1f77b4"); x$group_colours <- list(A = "#112233")
  expect_no_error(cs_config(write_cfg(x)))
})
test_that("the cs_init template mentions every option users can set", {
  tpl <- readLines(system.file("config", "contamscope.yml", package = "contamscope"))
  for (k in c("remove_species", "unit:", "cluster", "species_unassigned"))
    expect_true(any(grepl(k, tpl, fixed = TRUE)), info = k)
  expect_true(any(grepl("min_lib_reads:.*per group", tpl)), info = "min_lib_reads per group")
})

test_that("unknown keys stop in every section, all listed in one error", {
  x <- base_cfg()
  x$fliter <- list(min_reads_taxon = 50)
  x$columns$patients <- "pt"
  x$site <- list(proximall = list("Trachea"))
  x$filter <- list(min_read_taxon = 50, decontam = list(treshold = 0.5))
  x$verify <- list(pyhton = "python")
  x$report <- list(titel = "T")
  x$classifications[[1]]$refrence <- "r"
  x$classifications[[1]]$decontam <- list(metod = "none")
  e <- tryCatch(cs_config(write_cfg(x)), error = conditionMessage)
  for (k in c("fliter", "patients", "proximall", "min_read_taxon", "treshold", "pyhton", "titel", "refrence", "metod"))
    expect_match(e, paste0("'", k, "'"), fixed = TRUE)
  expect_match(e, "min_reads_taxon", fixed = TRUE)      # the allowed keys are listed
  expect_match(e, "classification 'c1'", fixed = TRUE)
})

test_that("every documented key is accepted", {
  x <- base_cfg()
  x$site <- list(proximal = list("Trachea"))
  x$filter <- list(min_reads_taxon = 5, min_lib_reads = list(A = 100, default = 20), remove_genera = list("Ralstonia"),
                   remove_species = list("Staphylococcus epidermidis"),
                   decontam = list(method = "auto", threshold = 0.1, levels = list("genus"), libraries = "groups",
                                   unit = "library", batch = FALSE, batch_combine = "minimum"))
  x$verify <- list(python = "python", required = TRUE)
  x$report <- list(title = "T", authors = list("A. Author"))
  x$classifications[[1]] <- c(x$classifications[[1]], list(classifier = "k", reference = "r", lineage = "l.tsv",
    taxonomy = "t", asv_table = "a", decontaminated = TRUE, pattern = "p", sample_regex = "s", profiler = "kraken2"))
  expect_no_error(cs_config(write_cfg(x)))
})

test_that("every unknown adapter is listed, together with the unknown keys", {
  x <- base_cfg()
  x$classifications <- list(list(id = "c1", platform = "P1", adapter = "nope1", path = "a"),
                            list(id = "c2", platform = "P1", adapter = "generic_tsv", path = "b"),
                            list(id = "c3", platform = "P1", adapter = "nope3", path = "c"))
  x$fliter <- list()
  e <- tryCatch(cs_config(write_cfg(x)), error = conditionMessage)
  for (k in c("'nope1' for c1", "'nope3' for c3", "'fliter'", "wf16s")) expect_match(e, k, fixed = TRUE)
  expect_false(grepl("for c2", e))
})

test_that("verify$required must be true or false", {
  x <- base_cfg(); x$verify <- list(required = "sometimes")
  expect_error(cs_config(write_cfg(x)), "verify\\$required must be true or false")
})
