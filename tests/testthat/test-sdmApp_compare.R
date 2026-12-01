test_that("sdmApp_compare tabulates and ranks fitted models", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  glm <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 3, uncertainty = FALSE, params = list(quadratic = TRUE)
  )
  bioclim <- sdmApp_fit(env, occ, "Faidherbia.albida", "bioclim",
    k = 3, uncertainty = FALSE
  )

  out <- sdmApp_compare(list(glm, NULL, bioclim), metric = "tss")
  expect_equal(nrow(out), 2)
  expect_false(is.unsorted(-out$tss))
  row <- out[out$method == "glm", ]
  expect_equal(row$auc, mean(glm$fold_metrics$auc))
  expect_equal(row$tss_sd, stats::sd(glm$fold_metrics$tss))
  expect_identical(row$model, "Generalized Linear Models")
  expect_identical(row$settings, "quadratic = TRUE")
  expect_identical(row$folds, "3 random")
  expect_equal(row$predictors, 3)
  expect_identical(out$settings[out$method == "bioclim"], "defaults")

  named <- sdmApp_compare(list(a = glm, b = bioclim))
  expect_setequal(named$model, c("a", "b"))
  expect_false(is.unsorted(-named$auc))

  expect_error(sdmApp_compare(list()), "no fitted model")
  expect_error(sdmApp_compare(list(1)), "sdmApp_fit")

  expect_drawable(h$plot_fold_metrics(list(glm, bioclim)))
  expect_drawable(h$plot_model_maps(list(glm, bioclim)))
  code <- h$script_compare(
    list(list(method = "glm"), list(method = "bioclim")), "auc"
  )
  expect_true(any(grepl(
    "sdmApp_compare(list(fit_glm, fit_bioclim), metric = \"auc\")", code,
    fixed = TRUE
  )))
  expect_null(h$script_compare(list(list(method = "glm")), "auc"))
})
