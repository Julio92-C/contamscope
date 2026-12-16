# decontam at ASV level (levels: [asv]) and the SCRuB step (filter$scrub)

# The toy's rows are genera; give it a second Ralstonia feature that is found only in the samples, so a
# genus holds one contaminant feature and one sample feature
toy_two_ralstonia <- function(levels = "asv", scrub = list()) {
  cfg <- cs_config(toy_config())
  cfg$filter$decontam$levels <- levels
  cfg$filter$scrub <- utils::modifyList(cfg$filter$scrub, scrub)
  p <- suppressWarnings(cs_check(cs_read(cfg)))
  ctl <- p$samples$sample_code[p$samples$is_control]
  for (id in names(p$tables)) {
    tab <- p$tables[[id]]
    r <- rownames(tab$counts)[tab$lineage$genus %in% "Ralstonia"]
    if (length(r) != 1) next
    new <- tab$counts[r, , drop = FALSE]; rownames(new) <- "Ralstonia_v2"
    new[, colnames(new) %in% ctl] <- 0
    new[, !colnames(new) %in% ctl] <- 300
    lin <- tab$lineage[r, , drop = FALSE]; rownames(lin) <- "Ralstonia_v2"
    tab$counts <- rbind(tab$counts, new); tab$lineage <- rbind(tab$lineage, lin)
    p$tables[[id]] <- tab
  }
  p
}

test_that("levels accept asv, and cs_rank at asv keeps the table's own rows", {
  cfg <- cs_config(toy_config())
  cfg$filter$decontam$levels <- c("asv")
  expect_equal(.decontam_cfg(cfg, "short_A_R1")$levels, "asv")
  cfg$filter$decontam$levels <- c("otu")
  expect_error(.decontam_cfg(cfg, "short_A_R1"), "asv, genus and/or species")
  p <- toy_project("filter")
  tab <- p$tables$short_A_R1
  rk <- cs_rank(tab, "asv")
  expect_setequal(rownames(rk), rownames(tab$counts)[rowSums(tab$counts) > 0])
})

test_that("at ASV level a contaminant feature is removed and a sample feature of the same genus is kept", {
  p <- cs_filter(toy_two_ralstonia("asv"))
  fo <- p$filtered$short_A_R1
  r <- rownames(fo$raw$counts)[fo$raw$lineage$genus %in% "Ralstonia" & rownames(fo$raw$counts) != "Ralstonia_v2"]
  expect_true(r %in% fo$removed)
  expect_false("Ralstonia_v2" %in% fo$removed)
  expect_false(r %in% rownames(fo$filt$counts))
  expect_true("Ralstonia_v2" %in% rownames(fo$filt$counts))
  expect_true(all(fo$flags$level == "asv"))
  expect_equal(sort(fo$removed), sort(as.character(fo$flags$taxon[fo$flags$contaminant])))
})

test_that("the scrub settings are validated", {
  cfg <- cs_config(toy_config())
  expect_false(cfg$filter$scrub$enabled)
  expect_false(cfg$filter$scrub$batch)
  cfg$filter$scrub$enabled <- "yes"
  expect_error(.scrub_cfg(cfg), "scrub enabled must be true or false")
  cfg$filter$scrub <- list(enabled = TRUE, batch = TRUE, extra = 1)
  expect_error(.scrub_cfg(cfg), "unknown scrub key")
})

test_that("SCRuB per batch only removes reads, leaves controls alone and is accounted for", {
  skip_if_not_installed("SCRuB")
  cfg <- cs_config(toy_config())
  cfg$filter$scrub <- list(enabled = TRUE, batch = TRUE)
  p <- cs_filter(suppressWarnings(cs_check(cs_read(cfg))))
  fo <- p$filtered$short_A_R1
  pre <- fo$pre_scrub$counts
  post <- fo$filt$counts
  smp <- intersect(fo$sample_libs, colnames(post))
  expect_true(all(post[, smp] <= pre[rownames(post), smp]))
  expect_equal(post[, fo$controls], pre[rownames(post), fo$controls])
  st <- fo$steps
  expect_true("SCRuB" %in% st$step)
  expect_equal(st$reads[st$step == "SCRuB"], sum(pre[, smp]) - sum(post[, smp]))
  expect_equal(sum(st$pct), 100, tolerance = 1e-8)
  expect_setequal(unique(fo$scrub$batch), c("B1", "B2", "B3", "B4"))
  expect_true(all(fo$scrub$p >= 0 & fo$scrub$p <= 1))
})

test_that("each batch is SCRuBbed against its own controls only", {
  skip_if_not_installed("SCRuB")
  cfg <- cs_config(toy_config())
  cfg$filter$scrub <- list(enabled = TRUE, batch = TRUE)
  p <- cs_filter(suppressWarnings(cs_check(cs_read(cfg))))
  fo <- p$filtered$short_A_R1
  s <- p$samples
  b1 <- intersect(s$sample_code[s$batch %in% "B1"], colnames(fo$pre_scrub$counts))
  ctl <- b1[s$is_control[match(b1, s$sample_code)]]
  smp <- setdiff(b1, ctl)
  sub <- fo$pre_scrub$counts[, c(smp, ctl)]; sub <- sub[rowSums(sub) > 0, ]
  md <- data.frame(is_control = colnames(sub) %in% ctl, sample_type = ifelse(colnames(sub) %in% ctl, "control", "sample"),
                   row.names = colnames(sub))
  set.seed(cfg$seed)
  utils::capture.output(r <- suppressMessages(SCRuB::SCRuB(t(sub), md)))
  direct <- t(r$decontaminated_samples)
  expect_equal(unname(fo$filt$counts[rownames(direct), colnames(direct)]), unname(direct))
})

test_that("a batch without controls is left as it was, and the run says so", {
  skip_if_not_installed("SCRuB")
  cfg <- cs_config(toy_config())
  cfg$filter$scrub <- list(enabled = TRUE, batch = TRUE)
  p <- cs_read(cfg)
  ctl <- p$samples$is_control & p$samples$batch %in% "B4"
  p$samples$batch[ctl] <- "B3"
  w <- testthat::capture_warnings(p <- cs_check(p))
  expect_true(any(grepl("batch B4 has no negative control: SCRuB leaves it unchanged", w)))
  p <- suppressWarnings(cs_filter(p))
  fo <- p$filtered$short_A_R1
  b4 <- intersect(p$samples$sample_code[p$samples$batch %in% "B4"], fo$sample_libs)
  expect_equal(fo$filt$counts[, b4], fo$pre_scrub$counts[rownames(fo$filt$counts), b4])
  expect_true("B4" %in% fo$scrub_skipped)
})

test_that("SCRuB is refused on a precomputed table", {
  cfg <- cs_config(toy_config())
  cfg$filter$scrub <- list(enabled = TRUE, batch = FALSE)
  cfg$filter$decontam$method <- "precomputed"
  p <- cs_read(cfg)
  expect_error(suppressWarnings(cs_check(p)), "SCRuB cannot run on a precomputed")
})

test_that("a full run with ASV-level decontam and SCRuB passes the independent verification", {
  skip_if_not_installed("SCRuB")
  skip_if_not(nzchar(Sys.which("uv")) || nzchar(Sys.which("python")), "no Python available")
  d <- withr::local_tempdir()
  file.copy(list.files(dirname(toy_config()), full.names = TRUE), d)
  y <- yaml::read_yaml(file.path(d, "contamscope.yml"))
  y$filter$decontam$levels <- list("asv")
  y$filter$decontam$batch <- TRUE
  y$filter$decontam$batch_combine <- "fisher"
  y$filter$scrub <- list(enabled = TRUE, batch = TRUE)
  yaml::write_yaml(y, file.path(d, "contamscope.yml"))
  p <- suppressMessages(suppressWarnings(cs_run(file.path(d, "contamscope.yml"), out_dir = tempfile("csscrub"),
                                                verify = TRUE, permutations = 99)))
  expect_gt(nrow(p$verify), 100)
  expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  for (id in names(p$filtered)) expect_true(sprintf("%s|steps|SCRuB|pct", id) %in% p$verify$id, info = id)
  expect_true(any(grepl("|scrub_only_removes", p$verify$id, fixed = TRUE)))
})

test_that("the ampliseq adapters keep each ASV as its own row when decontam scores ASVs", {
  d <- withr::local_tempdir()
  src <- file.path(fx_dir(), "amp")
  dir.create(file.path(d, "amp", "dada2"), recursive = TRUE)
  file.copy(file.path(fx_dir(), "samples.tsv"), d)
  asv <- readLines(file.path(src, "dada2", "ASV_table.tsv"))
  tax <- readLines(file.path(src, "dada2", "ASV_tax_species.user.tsv"))
  # a5: a second Staphylococcus hominis variant, found only in the controls
  writeLines(c(asv, "a5\t0\t0\t0\t0\t60\t50"), file.path(d, "amp", "dada2", "ASV_table.tsv"))
  writeLines(c(tax, sub("^a1\t", "a5\t", tax[grepl("^a1\t", tax)])), file.path(d, "amp", "dada2", "ASV_tax_species.user.tsv"))
  amp <- list(id = "amp", platform = "P1", adapter = "ampliseq_dada2", path = "amp")
  cfg_for <- function(levels) {
    y <- list(project = "fx", sample_sheet = "samples.tsv",
              columns = list(sample_code = "code", group = "grp", is_control = "ctrl", patient = "pt", batch = "bt", dna_conc = "dna"),
              groups = c("N", "T"), classifications = list(amp),
              filter = list(min_reads_taxon = 1, min_lib_reads = 10, decontam = list(levels = as.list(levels))))
    f <- file.path(d, paste0("cfg_", paste(levels, collapse = "_"), ".yml")); yaml::write_yaml(y, f); f
  }
  ta <- cs_read(cfg_for("asv"))$tables$amp
  expect_true(all(c("a1", "a5") %in% rownames(ta$counts)))
  expect_equal(ta$lineage["a1", "species"], ta$lineage["a5", "species"])
  tg <- cs_read(cfg_for("genus"))$tables$amp
  expect_false(any(c("a1", "a5") %in% rownames(tg$counts)))     # merged by lineage, as before
  expect_equal(sum(tg$counts), sum(ta$counts))
})
