sg <- function(...) system.file("extdata", "shotgun", ..., package = "contamscope", mustWork = TRUE)
sg_cfg <- function() list(base_dir = sg())
reads_of <- function(tab, rank, taxon) sum(tab$counts[tab$lineage[[rank]] %in% taxon, , drop = FALSE])
col_of <- function(tab, lib, keep) sum(tab$counts[keep, lib])

test_that("kraken2 reads direct counts and lineage from 6- and 8-column Kraken2 and Bracken reports", {
  t <- adapt_kraken2(list(adapter = "kraken2", path = sg("kraken2")), sg_cfg())
  expect_setequal(colnames(t$counts), c("S1", "S2", "C1"))
  expect_equal(colSums(t$counts)[c("S1", "S2", "C1")], c(S1 = 100, S2 = 100, C1 = 80))     # Bracken: no unclassified row
  li <- t$lineage
  expect_equal(col_of(t, "S1", li$domain == "unassigned"), 10)
  expect_equal(col_of(t, "S1", li$genus %in% "Escherichia" & is.na(li$species)), 30)
  expect_equal(col_of(t, "S1", li$species %in% "Escherichia coli"), 50)
  expect_equal(li$family[li$species %in% "Escherichia coli"], "Enterobacteriaceae")
  expect_equal(col_of(t, "S1", li$phylum %in% "Chordata"), 5)
  expect_equal(col_of(t, "S1", li$domain %in% "Viruses"), 5)                         # an acellular root (R1), not a D
  expect_match(attr(t, "adapter_notes"), "no unclassified row in the report of C1")
  expect_equal(col_of(t, "S2", li$genus %in% "Streptococcus"), 35)               # the 8-column report
  expect_equal(col_of(t, "C1", li$species %in% "Streptococcus gordonii"), 80)    # the Bracken report
  expect_true(isTRUE(attr(t, "shotgun"))); expect_equal(attr(t, "units"), "reads")
  t2 <- adapt_kraken2(list(adapter = "kraken2", path = sg("kraken2"), pattern = "*kraken2*", sample_regex = "^(S\\d)\\."), sg_cfg())
  expect_setequal(colnames(t2$counts), c("S1", "S2"))
  expect_error(adapt_kraken2(list(adapter = "kraken2", path = sg("kraken2"), sample_regex = "^(X\\d)"), sg_cfg()), "does not match")
})

test_that("taxpasta gives the same genus and species counts as the Kraken2 reports", {
  k <- adapt_kraken2(list(adapter = "kraken2", path = sg("kraken2")), sg_cfg())
  t <- adapt_taxpasta(list(adapter = "taxpasta", path = sg("taxpasta_kraken2.tsv"), profiler = "kraken2"), sg_cfg())
  for (r in c("genus", "species")) expect_equal(cs_rank(t, r, c("S1", "S2", "C1")), cs_rank(k, r, c("S1", "S2", "C1")), info = r)
  expect_equal(col_of(t, "S1", t$lineage$domain == "unassigned"), 10)
  expect_equal(t$lineage$phylum[t$lineage$species %in% "Homo sapiens"], "Chordata")
  expect_equal(t$lineage$domain[t$lineage$species %in% "Homo sapiens"], "Eukaryota")
  expect_equal(col_of(t, "S1", t$lineage$domain %in% "Viruses"), 5)
  expect_error(adapt_taxpasta(list(adapter = "taxpasta", path = sg("taxpasta_kraken2.tsv")), sg_cfg()), "set 'profiler:'")
  # MetaPhlAn through taxpasta: cumulative ranks, so species rows only, as relative abundances
  mp <- adapt_taxpasta(list(adapter = "taxpasta", path = sg("taxpasta_metaphlan.tsv"), profiler = "metaphlan"), sg_cfg())
  expect_equal(attr(mp, "units"), "relative")
  expect_equal(unname(colSums(mp$counts)), c(1e6, 1e6))
  expect_equal(col_of(mp, "S2", mp$lineage$species %in% "Streptococcus gordonii"), 1e6 * 350 / 950)
  expect_true(all(!is.na(mp$lineage$species)))
})

test_that("metaphlan keeps species rows only: estimated reads from profiles, parts per million from a merged table", {
  p <- adapt_metaphlan(list(adapter = "metaphlan", path = sg("metaphlan_profiles")), sg_cfg())
  expect_equal(attr(p, "units"), "reads")
  expect_equal(colSums(p$counts)[c("S1", "C1")], c(S1 = 1000, C1 = 1250))             # species + unclassified, no double counting
  expect_equal(col_of(p, "S1", p$lineage$species %in% "Escherichia coli"), 900)
  m <- adapt_metaphlan(list(adapter = "metaphlan", path = sg("metaphlan_merged.tsv"), sample_regex = "^(.*)_profile$"), sg_cfg())
  expect_equal(attr(m, "units"), "relative")
  expect_equal(unname(colSums(m$counts)), rep(1e6, 3))
  expect_equal(col_of(m, "S2", m$lineage$genus %in% "Streptococcus"), 35e4)
  expect_equal(col_of(m, "C1", m$lineage$domain == "unassigned"), 20e4)
  expect_equal(m$lineage$order[m$lineage$species %in% "Streptococcus gordonii"], "Lactobacillales")
})

test_that("a shotgun project runs end to end; host and unclassified reads are their own filter steps", {
  d <- tempfile("sg"); dir.create(d)
  writeLines(c("sample_code\tgroup\tis_control", "S1\tA\tno", "S2\tB\tno", "C1\t\tyes"), file.path(d, "samples.tsv"))
  yaml::write_yaml(list(
    project = "shotgun_toy", sample_sheet = "samples.tsv", groups = list("A", "B"),
    columns = list(sample_code = "sample_code", group = "group", is_control = "is_control"),
    classifications = list(
      list(id = "k2", platform = "Shotgun", adapter = "kraken2", path = file.path(sg("kraken2"), "*report*"), classifier = "Kraken2", reference = "Std"),
      list(id = "tp", platform = "Shotgun", adapter = "taxpasta", path = sg("taxpasta_kraken2.tsv"), profiler = "kraken2", classifier = "taxpasta", reference = "Std"),
      list(id = "mpa", platform = "MetaPhlAn", adapter = "metaphlan", path = sg("metaphlan_merged.tsv"),
           sample_regex = "^(.*)_profile$", classifier = "MetaPhlAn", reference = "mpa")),
    filter = list(min_reads_taxon = 1, min_lib_reads = 1, decontam = list(method = "none"))), file.path(d, "contamscope.yml"))
  skip_if_not(nzchar(Sys.which("uv")) || nzchar(Sys.which("python")), "no Python for the verification")
  p <- suppressMessages(suppressWarnings(cs_run(file.path(d, "contamscope.yml"), out_dir = file.path(d, "out"),
                                                verify = TRUE, permutations = 9)))
  expect_false("k2" %in% p$pending)                                                   # a glob path is read
  st <- p$filtered$k2$steps
  expect_equal(st$step[1:3], c("unclassified", "host", "other non-bacterial"))
  # S1 + S2 tissue reads 200: unclassified 15, host 5, viruses 5
  expect_equal(st$reads[1:3], c(15, 5, 5))
  expect_equal(sum(st$pct), 100)
  expect_equal(p$filtered$tp$steps$reads, st$reads)
  expect_true(any(grepl("mpa: relative abundances", p$notes)))
  expect_true(all(p$verify$pass), info = paste(p$verify$id[!p$verify$pass], collapse = "; "))
  idx <- cs_figures(p, dir = file.path(d, "figs"), stage = 1, verify = FALSE)
  r <- idx[idx$id == "01", ]
  expect_equal(r$status[r$platform == "MetaPhlAn"], "skipped")
  expect_match(r$reason[r$platform == "MetaPhlAn"], "relative abundances")
  expect_equal(r$status[r$platform == "Shotgun"], "written")
  amp <- toy_project("filter")
  expect_equal(amp$filtered[[1]]$steps$step, c("non-bacterial / unassigned", "taxon below read minimum", "removed genera",
                                               "decontam", "libraries below depth", "retained"))   # amplicon tables unchanged
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  units <- vapply(Filter(function(f) grepl("^mpa\\|.*median_reads$", f$id), fj), `[[`, "", "unit")
  expect_true(length(units) > 0 && all(units == "parts per million"))
})
