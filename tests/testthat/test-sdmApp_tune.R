test_that("settings are validated and default grids are provided", {
  expect_equal(sdmApp:::method_params("bioclim"), list())
  expect_equal(
    sdmApp:::method_params("maxnet", list(regmult = 2)),
    list(regmult = 2, classes = "auto")
  )
  expect_error(
    sdmApp:::method_params("glm", list(foo = 1)),
    "Unknown setting.*foo.*quadratic"
  )
  expect_error(
    sdmApp:::method_params("bioclim", list(foo = 1)), "no settings"
  )
  expect_error(sdmApp_tuning_grid("domain"), "no settings to tune")
  for (m in c("glm", "maxent", "maxnet", "brt", "rf", "svm")) {
    grid <- sdmApp_tuning_grid(m)
    expect_s3_class(grid, "data.frame")
    expect_true(all(names(grid) %in% names(sdmApp:::default_params(m))))
  }
  expect_equal(max(sdmApp_tuning_grid("rf", n_predictors = 2)$mtry), 2)
})

test_that("the quadratic GLM formula handles any predictor name", {
  x <- data.frame(`a b` = 1:3, c = 4:6, f = factor(1:3), check.names = FALSE)
  f <- sdmApp:::glm_formula(x, quadratic = TRUE)
  expect_identical(
    deparse(f[[3]], width.cutoff = 500),
    "`a b` + c + f + I(`a b`^2) + I(c^2)"
  )
  expect_identical(deparse(sdmApp:::glm_formula(x)), "pa ~ .")
})

test_that("sdmApp_tune ranks settings by cross-validation", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  tuning <- sdmApp_tune(env, occ, "Faidherbia.albida",
    method = "glm", k = 3, metric = "tss"
  )
  expect_s3_class(tuning, "sdmApp_tuning")
  expect_output(print(tuning), "Best settings: quadratic")
  res <- tuning$results
  expect_equal(nrow(res), 2)
  expect_false(is.unsorted(-res$tss))
  expect_identical(tuning$best, list(quadratic = res$quadratic[[1]]))

  # The tuning metrics are those of sdmApp_fit() with the same settings.
  for (i in 1:2) {
    fit <- sdmApp_fit(env, occ, "Faidherbia.albida",
      method = "glm", k = 3, params = list(quadratic = res$quadratic[[i]]),
      uncertainty = FALSE
    )
    expect_equal(mean(fit$fold_metrics$tss), res$tss[[i]])
    expect_equal(mean(fit$fold_metrics$auc), res$auc[[i]])
  }
  quadratic <- sdmApp_fit(env, occ, "Faidherbia.albida",
    method = "glm", k = 3, params = list(quadratic = TRUE)
  )
  terms <- names(stats::coef(quadratic$model))
  expect_true(any(grepl("^2", terms, fixed = TRUE)))
  expect_equal(quadratic$settings$params, list(quadratic = TRUE))

  # A custom grid, and invalid ones.
  custom <- sdmApp_tune(env, occ, "Faidherbia.albida",
    method = "glm", k = 3, grid = data.frame(quadratic = TRUE)
  )
  expect_equal(nrow(custom$results), 1)
  expect_error(
    sdmApp_tune(env, occ, "Faidherbia.albida", "glm",
      grid = data.frame(foo = 1)
    ),
    "Unknown setting"
  )
  expect_error(
    sdmApp_fit(env, occ, "Faidherbia.albida", "glm", params = list(C = 1)),
    "Unknown setting"
  )
})

test_that("random methods give reproducible fits and tunings", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo", "randomForest")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env, n = 300)
  grid <- data.frame(mtry = 2, nodesize = 10)
  a <- sdmApp_fit(env, occ, "Faidherbia.albida", "rf",
    k = 2, params = as.list(grid), uncertainty = FALSE
  )
  set.seed(123)
  b <- sdmApp_fit(env, occ, "Faidherbia.albida", "rf",
    k = 2, params = as.list(grid), uncertainty = FALSE
  )
  expect_identical(a$fold_metrics, b$fold_metrics)
  expect_identical(terra::values(a$prediction), terra::values(b$prediction))
  expect_equal(a$model$mtry, 2)
  tuning <- sdmApp_tune(env, occ, "Faidherbia.albida", "rf",
    k = 2, grid = grid
  )
  expect_equal(tuning$results$auc, mean(a$fold_metrics$auc))
})
