background_data <- function() {
  path <- function(f) system.file("extdata", f, package = "sdmApp")
  env <- sdmApp_read_layers(path(c("bio1.tif", "bio12.tif")))
  occ <- utils::read.csv2(path("Niakhar.csv"))
  presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
  list(env = env, presence = presence[1:30, ])
}

test_that("background points avoid presence cells and are reproducible", {
  d <- background_data()
  a <- sdmApp_background(d$presence, d$env, n = 200, species = "My sp.")
  expect_identical(names(a), c("x", "y", "My.sp."))
  expect_equal(sum(a$My.sp. == 0), 200)
  background_cells <- terra::cellFromXY(d$env, as.matrix(a[a$My.sp. == 0, 1:2]))
  presence_cells <- terra::cellFromXY(d$env, as.matrix(d$presence))
  expect_length(intersect(background_cells, presence_cells), 0)
  expect_identical(
    sdmApp_background(d$presence, d$env, n = 200, species = "My sp."), a
  )
})

test_that("a buffer keeps the background near the presences", {
  d <- background_data()
  out <- suppressWarnings(
    sdmApp_background(d$presence, d$env, n = 100, species = "sp", buffer = 1)
  )
  bg <- terra::vect(as.matrix(out[out$sp == 0, 1:2]), crs = "EPSG:4326")
  pres <- terra::vect(as.matrix(d$presence), crs = "EPSG:4326")
  nearest <- apply(terra::distance(bg, pres), 1, min)
  expect_true(all(nearest <= 1000))
  expect_gt(length(nearest), 50)
  # Background cells are distinct.
  expect_false(anyDuplicated(
    terra::cellFromXY(d$env, as.matrix(out[out$sp == 0, 1:2]))
  ) > 0)
  expect_error(
    sdmApp_background(d$presence, d$env, buffer = -1), "positive distance"
  )
})

test_that("a bias surface sets where background points are drawn", {
  d <- background_data()
  bias <- d$env[["bio1"]]
  middle <- mean(as.vector(terra::ext(bias))[1:2])
  terra::values(bias) <- ifelse(
    terra::xFromCell(bias, seq_len(terra::ncell(bias))) > middle, 1, 0
  )
  out <- sdmApp_background(d$presence, d$env,
    n = 300, species = "sp", bias = bias
  )
  expect_true(all(out$x[out$sp == 0] > middle))
  # Weights steer the draw: a heavier half gets more points.
  terra::values(bias) <- ifelse(
    terra::xFromCell(bias, seq_len(terra::ncell(bias))) > middle, 9, 1
  )
  out <- sdmApp_background(d$presence, d$env,
    n = 300, species = "sp", bias = bias
  )
  expect_gt(mean(out$x[out$sp == 0] > middle), 0.7)
  expect_error(
    sdmApp_background(d$presence, d$env, bias = matrix(1)), "SpatRaster"
  )
  terra::values(bias) <- -1
  expect_error(
    sdmApp_background(d$presence, d$env, bias = bias), "negative"
  )
})

test_that("asking for more background than available cells warns", {
  d <- background_data()
  expect_warning(
    out <- sdmApp_background(d$presence, d$env,
      n = 1e5, species = "sp", buffer = 0.5
    ),
    "Only .* background points"
  )
  expect_gt(sum(out$sp == 0), 0)
})

test_that("balanced weights give presences and absences equal weight", {
  pa <- c(1, 1, 0, 0, 0, 0)
  w <- sdmApp:::balanced_weights(pa)
  expect_equal(sum(w[pa == 1]), sum(w[pa == 0]))
  expect_equal(w[pa == 1], c(1, 1))
})

test_that("GLM and BRT can weight presences and background equally", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  plain <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 2, uncertainty = FALSE
  )
  balanced <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 2, uncertainty = FALSE, params = list(balanced = TRUE)
  )
  pa <- balanced$data$pa
  expect_equal(
    balanced$model$prior.weights, sdmApp:::balanced_weights(pa),
    ignore_attr = TRUE
  )
  # With equal weights the fitted values average 0.5 on the weighted scale.
  w <- balanced$model$prior.weights
  expect_equal(sum(w * stats::fitted(balanced$model)) / sum(w), 0.5,
    tolerance = 1e-6
  )
  expect_false(isTRUE(all.equal(
    stats::coef(plain$model), stats::coef(balanced$model)
  )))
  expect_error(
    sdmApp_fit(env, occ, "Faidherbia.albida", "rf",
      params = list(balanced = TRUE)
    ),
    "Unknown setting"
  )
  skip_on_cran()
  skip_if_not_installed("gbm")
  brt <- sdmApp_fit(env, occ, "Faidherbia.albida", "brt",
    k = 2, uncertainty = FALSE, params = list(balanced = TRUE)
  )
  expect_s3_class(brt$model, "gbm")
})
