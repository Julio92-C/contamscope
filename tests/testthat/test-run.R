test_that("cs_run writes every output and a findings file whose numbers match the project", {
  out <- tempfile("csrun")
  p <- suppressWarnings(cs_run(toy_config(), out_dir = out, verify = FALSE, permutations = 99))
  expect_true(dir.exists(p$out_dir))
  for (f in c("filter_steps.csv", "decontam_thresholds.csv", "decontam_classes.csv", "groups.csv", "genus_by_group.csv",
              "top_genera.csv", "beneath.csv", "core.csv", "intersections.csv", "resampling.csv", "robust_grid.csv",
              "agreement.csv", "cross_platform.csv", "variance_explained.csv", "per_patient.csv", "findings.json",
              "run_log.txt", "standard/samples.tsv", "standard/params.json", "standard/short_A_R1_counts.tsv"))
    expect_true(file.exists(file.path(p$out_dir, f)), info = f)
  fj <- jsonlite::read_json(file.path(p$out_dir, "findings.json"))
  ids <- vapply(fj, `[[`, "", "id")
  v <- function(id) fj[[match(id, ids)]]$value
  expect_equal(v("short_A_R1|High|libraries"), 24)
  expect_equal(v("short_A_R1|core"), nrow(p$summary$short_A_R1$core))
  expect_true("robust|more High than Normal libraries carry > 10% Haemophilus" %in% ids)
  expect_equal(sum(unlist(lapply(fj[grepl("^short_A_R1[|]steps[|]", ids)], `[[`, "value"))), 100, tolerance = 1e-3)
})
