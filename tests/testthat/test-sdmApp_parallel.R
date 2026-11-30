test_that("sdm_lapply runs tasks in order, sequentially or in parallel", {
  expect_identical(sdmApp:::sdm_lapply(1:3, sqrt), lapply(1:3, sqrt))
  expect_error(sdmApp:::sdm_lapply(1:3, sqrt, cores = 0), "positive number")
  expect_error(sdmApp:::sdm_lapply(1:3, sqrt, cores = NA), "positive number")
  skip_on_cran()
  expect_identical(
    sdmApp:::sdm_lapply(1:4, function(i, k) i * k, k = 2, cores = 2),
    lapply(1:4, function(i) i * 2)
  )
})

# Workers load the installed sdmApp: during development it may be an older
# version, so these tests are skipped when it lacks the functions needed.
in_parallel <- function(expr) {
  tryCatch(expr, error = function(e) {
    if (grepl("could not find|not found", conditionMessage(e))) {
      testthat::skip("The installed sdmApp is older than the one being tested.")
    }
    stop(e)
  })
}

test_that("tuning and null models give the same results on several cores", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env, n = 300)
  grid <- data.frame(quadratic = c(FALSE, TRUE))

  one <- sdmApp_tune(env, occ, "Faidherbia.albida", "glm", k = 2, grid = grid)
  two <- in_parallel(sdmApp_tune(env, occ, "Faidherbia.albida", "glm",
    k = 2, grid = grid, cores = 2
  ))
  expect_identical(two$results, one$results)

  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 2, uncertainty = FALSE
  )
  expect_identical(
    in_parallel(sdmApp_null(fit, n = 4, cores = 2)),
    sdmApp_null(fit, n = 4)
  )
})

test_that("the interface uses several cores only for slow tasks", {
  h <- app_helpers()
  expect_identical(h$app_cores("glm", 99), 1L)
  expect_identical(h$app_cores("bioclim", 99), 1L)
  expect_identical(h$app_cores("brt", 2), 1L)
  old <- options(sdmApp.cores = 3)
  on.exit(options(old), add = TRUE)
  expect_identical(h$app_cores("brt", 12), 3L)
})
