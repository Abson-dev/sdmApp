toy_fit <- function() {
  set.seed(1)
  n <- 300
  dat <- data.frame(a = stats::rnorm(n), b = stats::rnorm(n))
  dat$pa <- stats::rbinom(n, 1, stats::plogis(2 * dat$a))
  list(
    method = "glm", predictors = c("a", "b"), data = dat,
    model = stats::glm(pa ~ a, data = dat, family = stats::binomial())
  )
}

test_that("marginal curves hold the other predictors at their median", {
  fit <- toy_fit()
  curves <- sdmApp_response(fit, n = 5)
  expect_identical(sdmApp_response(fit, n = 5, type = "marginal"), curves)
  a <- curves[curves$variable == "a", ]
  expect_equal(nrow(a), 5)
  grid <- data.frame(a = a$value, b = stats::median(fit$data$b))
  expected <- stats::predict(fit$model, grid, type = "response")
  expect_equal(a$prediction, as.numeric(expected))
})

test_that("partial dependence averages over the observed data", {
  fit <- toy_fit()
  curves <- sdmApp_response(fit, n = 7, type = "partial")
  a <- curves[curves$variable == "a", ]
  # Each value: the mean prediction with `a` set to it for every point.
  manual <- vapply(a$value, function(v) {
    d <- fit$data
    d$a <- v
    mean(stats::predict(fit$model, d, type = "response"))
  }, numeric(1))
  expect_equal(a$prediction, manual)
  # A predictor the model ignores gives a flat curve.
  b <- curves[curves$variable == "b", ]
  expect_equal(diff(range(b$prediction)), 0)
  # Larger data are sampled, reproducibly.
  small <- sdmApp_response(fit, n = 7, type = "partial", sample = 50)
  expect_identical(
    sdmApp_response(fit, n = 7, type = "partial", sample = 50), small
  )
  expect_false(isTRUE(all.equal(small, curves)))
  expect_error(sdmApp_response(fit, type = "ice"), "should be one of")
})

test_that("partial dependence works for ensembles and in the interface", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  glm <- sdmApp_fit(env[[c("bio1", "bio12")]], occ, "Faidherbia.albida",
    "glm",
    k = 2, uncertainty = FALSE
  )
  bioclim <- sdmApp_fit(env[[c("bio12", "Elev")]], occ, "Faidherbia.albida",
    "bioclim",
    k = 2, uncertainty = FALSE
  )
  ens <- sdmApp_ensemble(list(glm, bioclim), "equal", min_auc = 0)
  curves <- sdmApp_response(ens, n = 10, type = "partial")
  expect_setequal(unique(curves$variable), c("bio1", "bio12", "Elev"))
  expect_true(all(is.finite(curves$prediction)))
  expect_drawable(h$plot_response_curves(glm, "partial"))
})
