test_that("the exported API is exactly the documented 29 objects", {
  expected <- c("CS_RANKS", "cs_adapters", "cs_check", "cs_collapse", "cs_cols", "cs_config", "cs_confound",
                "cs_decontam", "cs_decontam_flags", "cs_draft_source", "cs_figures", "cs_filter", "cs_findings",
                "cs_init", "cs_meta", "cs_palette", "cs_path", "cs_rank", "cs_read", "cs_rel", "cs_robust",
                "cs_rows", "cs_run", "cs_sample_sheet", "cs_summary", "cs_table", "cs_verify", "cs_write",
                "kraken2_report_lineage")
  expect_setequal(getNamespaceExports("contamscope"), expected)
})
