# Functions that set a seed must leave the user's random numbers alone.
expect_state_kept <- function(expr) {
  set.seed(3)
  before <- sdmApp:::random_state()
  force(expr)
  testthat::expect_identical(sdmApp:::random_state(), before)
}

test_that("the random state is restored, even when there was none", {
  old <- random_state()
  on.exit(restore_random_state(old), add = TRUE)
  set.seed(3)
  state <- random_state()
  stats::runif(5)
  restore_random_state(state)
  expect_identical(random_state(), state)
  restore_random_state(NULL)
  expect_null(random_state())
  expect_no_error(restore_random_state(NULL))
})

test_that("sampling functions keep the user's random state", {
  env <- small_env()
  expect_state_kept(sdmApp_vif(env))
  presence <- terra::spatSample(env[[1]], 20, xy = TRUE, na.rm = TRUE)
  expect_state_kept(sdmApp_background(presence, env, n = 50))
  expect_state_kept(sdmApp_background(presence, env, n = 50, buffer = 5))
})

test_that("modelling functions keep the user's random state", {
  skip_if_not_installed("dismo")
  h <- app_helpers()
  env <- small_env()
  occ <- small_occ(h, env, n = 300)
  species <- "Faidherbia.albida"
  expect_state_kept(fit <- sdmApp_fit(env, occ, species, "glm", k = 3))
  expect_state_kept(sdmApp_importance(fit, n_rep = 2))
  expect_state_kept(
    sdmApp_response(fit, n = 5, type = "partial", sample = 50)
  )
  expect_state_kept(sdmApp_null(fit, n = 2))
  expect_state_kept(sdmApp_ensemble(list(fit, fit)))
  skip_if_not_installed("maxnet")
  expect_state_kept(sdmApp_tune(env, occ, species,
    method = "maxnet", k = 3,
    grid = sdmApp_tuning_grid("maxnet", length(names(env)))[1:2, ]
  ))
})

test_that("environmental folds keep the user's random state", {
  skip_if_not_installed("blockCV")
  h <- app_helpers()
  env <- small_env()
  occ <- small_occ(h, env, n = 300)
  expect_state_kept(
    sdmApp_cluster_folds(occ, env, "Faidherbia.albida", k = 3)
  )
})
