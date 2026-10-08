cs_run <- function(config, out_dir = NULL, verify = TRUE, permutations = 999) {
  p <- cs_check(cs_read(config))
  p <- cs_filter(p); p <- cs_decontam(p); p <- cs_summary(p); p <- cs_robust(p)
  p <- cs_confound(p, permutations = permutations)
  base <- out_dir %||% cs_path(p$config, p$config$out_dir)
  p$out_dir <- file.path(base, paste0(format(Sys.Date()), "_", p$config$project))
  cs_write(p, p$out_dir)
  if (verify) p <- cs_verify(p, p$out_dir)
  invisible(p)
}
