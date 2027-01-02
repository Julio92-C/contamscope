test_that("citation() gives the package, its author and its version", {
  ct <- utils::readCitationFile(system.file("CITATION", package = "contamscope", mustWork = TRUE), meta = list(Version = "9.9.9"))
  expect_match(ct$title, "^contamscope: ")
  expect_equal(ct$author$family, "Ortega Cambara")
  expect_match(ct$note, "9.9.9", fixed = TRUE)
})

test_that("CITATION.cff, which GitHub and Zenodo read, has the package's version", {
  f <- test_path("..", "..", "CITATION.cff")
  skip_if_not(file.exists(f), "CITATION.cff is only in the repository")
  expect_equal(as.character(yaml::read_yaml(f)$version), as.character(utils::packageVersion("contamscope")))
})
