test_that("null models tell real signal from noise", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 3, uncertainty = FALSE
  )
  nl <- sdmApp_null(fit, n = 19)
  expect_s3_class(nl, "sdmApp_null")
  expect_output(print(nl), "shuffled presence/absence labels")
  expect_equal(dim(nl$null), c(19L, 3L))
  s <- nl$summary
  expect_identical(s$metric, c("auc", "tss", "boyce"))
  expect_equal(s$observed[1], mean(fit$fold_metrics$auc))
  # Shuffled labels carry no signal: null AUCs centre on 0.5.
  expect_lt(abs(s$null_mean[1] - 0.5), 0.05)
  # The p-value counts the observed model with the null models.
  null_auc <- nl$null$auc
  expect_equal(
    s$p_value[1], (1 + sum(null_auc >= s$observed[1])) / (19 + 1)
  )
  expect_lt(s$p_value[1], 0.1)
  # Reproducible.
  expect_identical(sdmApp_null(fit, n = 19), nl)

  # A predictor of pure noise gives a model that is not significant.
  noise <- env[["bio1"]]
  set.seed(3)
  terra::values(noise) <- stats::rnorm(terra::ncell(noise))
  names(noise) <- "noise"
  fit0 <- sdmApp_fit(noise, occ, "Faidherbia.albida", "glm",
    k = 3, uncertainty = FALSE
  )
  expect_gt(sdmApp_null(fit0, n = 19)$summary$p_value[1], 0.1)
})

test_that("sdmApp_null validates its input", {
  expect_error(sdmApp_null(list()), "sdmApp_fit")
  old <- structure(list(method = "glm"), class = "sdmApp_fit")
  expect_error(sdmApp_null(old), "Refit the model")
  fit <- structure(list(method = "glm", cv = list()), class = "sdmApp_fit")
  expect_error(sdmApp_null(fit, n = 0), "positive number")
})
