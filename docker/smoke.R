# Runs inside the image: the toy project end to end, with the independent Python verification.
library(contamscope)
cfg <- system.file("extdata", "toy", "contamscope.yml", package = "contamscope")
out <- file.path(tempdir(), "smoke")
p <- cs_run(cfg, out_dir = out, verify = TRUE, permutations = 99)
stopifnot(all(p$verify$pass))
idx <- cs_figures(p)
stopifnot(nrow(idx) > 0)
report <- system.file("report", package = "contamscope")
stopifnot(system2("uv", c("run", "--offline", "--project", report, "contamscope-draft", "--help"),
                  stdout = FALSE) == 0)
cat("SMOKE OK", as.character(packageVersion("contamscope")), "\n")
