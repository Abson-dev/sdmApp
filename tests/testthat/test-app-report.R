report_steps <- function(occ_path) {
  list(
    version = "1.0", date = "2026-11-30",
    env = list(
      type = "files",
      paths = system.file("extdata", c("bio1.tif", "bio12.tif"),
        package = "sdmApp"
      )
    ),
    occ = list(
      type = "file", file_type = "text", path = occ_path, sep = ";",
      dec = ",", lon = "X_WGS84", lat = "Y_WGS84",
      species = "Faidherbia.albida"
    ),
    models = list(list(
      method = "glm", predictors = c("bio1", "bio12"), k = 2,
      spatial = FALSE, null_n = 9
    ))
  )
}

test_that("the report script turns sections into headings", {
  h <- app_helpers()
  code <- h$report_script(report_steps("occ.csv"))
  expect_identical(code[1], "#' # Species distribution modelling report")
  expect_true("#' ## Models" %in% code)
  expect_true("#+ setup, include = FALSE" %in% code)
  expect_false(any(grepl("^# Created with", code)))
  expect_silent(parse(text = code))
})

test_that("the HTML report runs the analysis and is self-contained", {
  skip_on_cran()
  skip_if_not_installed("markdown", "1.5")
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  dir <- tempfile("sdmApp-report-test")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  occ_path <- file.path(dir, "occurrences.csv")
  occ <- utils::read.csv2(extdata("Niakhar.csv"))[1:300, ]
  utils::write.table(occ, occ_path, sep = ";", dec = ",", row.names = FALSE)

  wd <- getwd()
  out <- file.path(dir, "report.html")
  h$render_report(h$report_script(report_steps(occ_path)), out)
  expect_identical(getwd(), wd)
  expect_true(file.exists(out))

  html <- paste(readLines(out, warn = FALSE), collapse = "\n")
  expect_match(html, "Species distribution modelling report")
  expect_match(html, "<h2[^>]*>Models</h2>")
  # Results and maps are in the report, the maps embedded as images.
  expect_match(html, "Threshold (maximum TSS)", fixed = TRUE)
  expect_match(html, "null models", fixed = TRUE)
  expect_match(html, "data:image/png;base64", fixed = TRUE)
  # Nothing is fetched from the internet when the report is opened.
  expect_false(grepl("<(script|link)[^>]+https?://", html))
})
