test_that("cs_table standardises the lineage and keeps its metadata", {
  tab <- cs_table(matrix(1:6, 3, dimnames = list(c("a", "b", "c"), c("s1", "s2"))),
                  data.frame(Domain = c("Bacteria", "", "Bacteria"), Genus = c("Staphylococcus", "x", "Unknown")),
                  id = "t1", platform = "P1")
  expect_s3_class(tab, "cs_table")
  expect_equal(names(tab$lineage), CS_RANKS)
  expect_equal(tab$lineage$domain, c("Bacteria", "unassigned", "Bacteria"))
  expect_true(is.na(tab$lineage$genus[3]))
  expect_equal(cs_meta(tab, "platform"), "P1")
})

test_that("cs_rank aggregates to a rank and drops empty rows", {
  tab <- cs_table(matrix(c(1, 2, 0, 3, 0, 0), 3, dimnames = list(c("a", "b", "c"), c("s1", "s2"))),
                  data.frame(domain = "Bacteria", genus = c("G1", "G1", "G2")))
  g <- cs_rank(tab, "genus")
  expect_equal(rownames(g), "G1")
  expect_equal(unname(g[1, ]), c(3, 3))
  expect_equal(colSums(cs_rel(g)), c(s1 = 1, s2 = 1))
})

test_that("cs_collapse sums identical lineages and subsetting keeps attributes", {
  tab <- cs_table(matrix(1:4, 2, dimnames = list(c("a", "b"), c("s1", "s2"))),
                  data.frame(domain = "Bacteria", genus = c("G", "G")), id = "x")
  co <- cs_collapse(tab)
  expect_equal(nrow(co$counts), 1)
  expect_equal(unname(co$counts[1, ]), c(3, 7))
  expect_equal(cs_meta(cs_cols(co, "s1"), "id"), "x")
  expect_equal(nrow(cs_rows(tab, c(TRUE, FALSE))$lineage), 1)
})

test_that("cs_table rejects counts and lineage of different length", {
  expect_error(cs_table(matrix(1:4, 2), data.frame(genus = "G")), "different|rows")
})
