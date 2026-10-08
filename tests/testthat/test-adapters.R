cfg_for <- function(x) cs_config(fx_config(list(x)))
run_adapter <- function(x) cs_adapters()[[x$adapter]](x, cfg_for(x))

test_that("ampliseq_dada2 collapses ASVs, marks kingdom-only ASVs unassigned and builds species", {
  x <- list(id = "d", platform = "P", adapter = "ampliseq_dada2", path = "amp", decontaminated = TRUE)
  tab <- run_adapter(x)
  expect_s3_class(tab, "cs_table")
  expect_true("Staphylococcus hominis" %in% tab$lineage$species)
  expect_equal(sum(tab$counts[tab$lineage$domain == "unassigned", "S1"]), 500)
  dec <- attr(tab, "decontaminated")
  expect_false("Acinetobacter" %in% dec$lineage$genus)
})

test_that("ampliseq_kraken2 rebuilds an empty lineage from the Kraken2 report", {
  x <- list(id = "k", platform = "P", adapter = "ampliseq_kraken2", path = "amp")
  tab <- run_adapter(x)
  expect_equal(tab$lineage$genus[tab$lineage$species %in% "Staphylococcus hominis"], "Staphylococcus")
  expect_true("Haemophilus" %in% tab$lineage$genus)
  expect_equal(tab$lineage$phylum[tab$lineage$genus %in% "Haemophilus"], "Pseudomonadota")
  expect_true(all(tab$lineage$domain[is.na(tab$lineage$genus)] == "unassigned"))
})

test_that("kraken2_report_lineage follows the indentation", {
  lin <- kraken2_report_lineage(file.path(fx_dir(), "amp/kraken2/ASV_tax.ehomd.kraken2.report.txt"))
  expect_equal(unname(lin["15", c("D", "P", "G", "S")]), c("Bacteria", "Bacillota", "Staphylococcus", "Staphylococcus hominis"))
  expect_true(is.na(lin["21", "C"]))
})

test_that("wf16s reads the 8-rank tax column and keeps Unclassified as unassigned", {
  tab <- run_adapter(list(id = "w", platform = "P", adapter = "wf16s", path = "wf/abundance_table_species.tsv"))
  expect_equal(sort(stats::na.omit(tab$lineage$genus)), c("Escherichia", "Staphylococcus"))
  expect_equal(sum(tab$counts[tab$lineage$domain == "unassigned", ]), 40)
  expect_false("total" %in% colnames(tab$counts))
})

test_that("generic_tsv strips rank prefixes and collapses identical lineages", {
  tab <- run_adapter(list(id = "g", platform = "P", adapter = "generic_tsv", path = "generic/counts.tsv"))
  expect_equal(nrow(tab$counts), 2)
  expect_equal(unname(tab$counts[tab$lineage$genus %in% "Staphylococcus", "S1"]), 11)
  expect_true(is.na(tab$lineage$family[tab$lineage$genus %in% "Ralstonia"]))
})

test_that("biom reads JSON BIOM 1.0 sparse tables", {
  tab <- run_adapter(list(id = "b", platform = "P", adapter = "biom", path = "toy.biom"))
  expect_equal(unname(tab$counts[tab$lineage$genus %in% "Staphylococcus", ]), c(5, 7))
  expect_equal(unname(tab$counts[tab$lineage$domain == "unassigned", "S2"]), 3)
})

test_that("an HTML taxonomy file is refused with a clear message", {
  x <- list(id = "h", platform = "P", adapter = "ampliseq_dada2", path = "html")
  expect_error(run_adapter(x), "HTML")
})
