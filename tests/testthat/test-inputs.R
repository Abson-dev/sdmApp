# Inputs that real data bring: categorical layers, points without fold, file
# names with spaces, mostly empty rasters, and mistakes.

toy_data <- function() {
  layer <- function(values, name) {
    r <- terra::rast(
      nrows = 20, ncols = 20, xmin = 0, xmax = 2, ymin = 10, ymax = 12,
      crs = "EPSG:4326", vals = values
    )
    names(r) <- name
    r
  }
  set.seed(1)
  cover <- rep(c(1, 2), length.out = 400)
  cover[1:3] <- 7
  env <- c(
    layer(rep(1:20, 20) + stats::rnorm(400), "a"),
    layer(stats::rnorm(400), "b"),
    terra::as.factor(layer(cover, "cover"))
  )
  # No point falls on the three cells of category 7.
  xy <- terra::xyFromCell(env, sample(4:400, 120))
  a <- terra::extract(env[["a"]], xy)[, 1]
  occ <- sf::st_as_sf(
    data.frame(xy, sp = stats::rbinom(120, 1, stats::plogis((a - 10) / 4))),
    coords = c("x", "y"), crs = 4326
  )
  list(env = env, occ = occ)
}

test_that("points without fold are left out of the cross-validation", {
  skip_if_not_installed("dismo")
  d <- toy_data()
  env <- d$env[[c("a", "b")]]
  folds <- rep(1:3, 40)
  folds[c(2, 50)] <- NA
  fit <- sdmApp_fit(env, d$occ, "sp", fold_ids = folds)
  expect_equal(which(is.na(fit$oof$prediction)), c(2, 50))
  expect_equal(nrow(fit$data), 120)
  expect_equal(fit$settings$k, 3)
  # The same metrics as without these points.
  without <- sdmApp_fit(env, d$occ[-c(2, 50), ], "sp",
    fold_ids = folds[-c(2, 50)]
  )
  expect_equal(fit$fold_metrics, without$fold_metrics)
  expect_equal(sdmApp_ssb(fit), sdmApp_ssb(without))
  tuned <- sdmApp_tune(env, d$occ, "sp", "glm", fold_ids = folds)
  expect_equal(tuned$settings$k, 3)
})

test_that("models use, map and project categorical predictors", {
  skip_if_not_installed("dismo")
  d <- toy_data()
  fit <- sdmApp_fit(d$env, d$occ, "sp", k = 3)
  # No prediction for the category absent from the data, which is novel.
  missing <- is.na(terra::values(fit$prediction)[, 1])
  expect_identical(which(missing), 1:3)
  same <- sdmApp_project(fit, d$env)
  expect_equal(terra::values(same$change)[-(1:3), 1], rep(0, 397))
  expect_true(all(terra::values(same$mess)[1:3, 1] == -100))
  expect_false(anyNA(terra::values(same$mess)))
  expect_true(all(is.finite(sdmApp_importance(fit, 1)$importance)))

  # The same categories with other codes, or without categories.
  plain <- d$env
  plain[["cover"]] <- terra::as.int(d$env[["cover"]])
  recoded <- d$env
  codes <- terra::classify(
    plain[["cover"]], cbind(c(1, 2, 7), c(30, 20, 10))
  )
  levels(codes) <- data.frame(id = c(10, 20, 30), cover = c("7", "2", "1"))
  recoded[["cover"]] <- codes
  for (newenv in list(plain, recoded)) {
    p <- sdmApp_project(fit, newenv)
    expect_equal(terra::values(p$prediction), terra::values(same$prediction))
    expect_equal(terra::values(p$mess), terra::values(same$mess))
  }
  expect_error(
    sdmApp_fit(d$env, d$occ, "sp", "bioclim"), "continuous.*cover"
  )
})

test_that("random forests project to categories they do not know", {
  skip_if_not_installed("dismo")
  skip_if_not_installed("randomForest")
  d <- toy_data()
  fit <- sdmApp_fit(d$env, d$occ, "sp", "rf",
    k = 3, params = list(ntree = 20)
  )
  cover <- terra::as.int(d$env[["cover"]])
  cover[400] <- 9
  newenv <- d$env
  newenv[["cover"]] <- terra::as.factor(cover)
  p <- sdmApp_project(fit, newenv)
  expect_identical(which(is.na(terra::values(p$prediction)[, 1])), 400L)
  expect_equal(terra::values(p$mess)[400, 1], -100, ignore_attr = TRUE)
})

test_that("sdmApp_mess and sdmApp_vif handle categories and constants", {
  d <- toy_data()
  v <- sdmApp_vif(d$env)
  expect_identical(v$variable, c("a", "b"))
  constant <- d$env[["a"]] * 0 + 3
  names(constant) <- "k"
  v <- sdmApp_vif(c(d$env[[1:2]], constant))
  expect_identical(v$keep, c(TRUE, TRUE, FALSE))
  expect_error(sdmApp_vif(d$env[["cover"]]), "two continuous")

  m <- sdmApp_mess(constant, data.frame(k = c(3, 3)))
  expect_true(all(terra::values(m) == 0))
  # Reference given by codes.
  m <- sdmApp_mess(d$env[["cover"]], data.frame(cover = c(1, 2)))
  expect_identical(which(terra::values(m)[, 1] < 0), 1:3)
})

test_that("sdmApp_read_layers makes names valid and unique", {
  d <- toy_data()
  dirs <- file.path(tempfile("layers"), c("x", "y"))
  for (folder in dirs) dir.create(folder, recursive = TRUE)
  on.exit(unlink(dirname(dirs[1]), recursive = TRUE))
  paths <- c(
    file.path(dirs[1], "land use.tif"), file.path(dirs, "b-1.tif")
  )
  terra::writeRaster(terra::as.int(d$env[["cover"]]), paths[1])
  for (p in paths[2:3]) terra::writeRaster(d$env[["b"]], p)
  env <- sdmApp_read_layers(paths, categorical = "land use")
  expect_identical(names(env), c("land.use", "b.1", "b.1.1"))
  expect_identical(terra::is.factor(env), c(TRUE, FALSE, FALSE))
  # Also by the name of the layer.
  env <- sdmApp_read_layers(paths[1:2], categorical = "land.use")
  expect_true(terra::is.factor(env)[1])

  bands <- file.path(dirs[1], "bands.tif")
  terra::writeRaster(d$env[[1:2]], bands)
  expect_warning(sdmApp_read_layers(bands), "2 bands")
})

test_that("the background is complete when most cells are empty", {
  land <- terra::rast(
    nrows = 200, ncols = 200, xmin = 0, xmax = 2, ymin = 10, ymax = 12,
    crs = "EPSG:4326", vals = 1:40000
  )
  land[terra::init(land, "x") > 0.1] <- NA
  n_land <- sum(!is.na(terra::values(land)))
  presence <- terra::xyFromCell(land, c(1, 401))
  expect_no_warning(out <- sdmApp_background(presence, land, n = 1500))
  expect_equal(sum(out$species == 0), 1500)
  expect_false(anyNA(terra::extract(land, as.matrix(out[, 1:2]))))
  expect_equal(anyDuplicated(out[out$species == 0, 1:2]), 0)
  s <- sdmApp:::sample_cells(land, 1000)
  expect_equal(nrow(s), 1000)
  expect_equal(nrow(sdmApp:::sample_cells(land, 30000)), n_land)
})

test_that("unusable inputs give clear errors", {
  skip_if_not_installed("dismo")
  d <- toy_data()
  env <- d$env[[1:2]]
  fit <- function(e = env, o = d$occ, ...) sdmApp_fit(e, o, "sp", ...)
  renamed <- function(x) stats::setNames(env, x)
  expect_error(fit(renamed(c("land use", "b"))), "'land use'")
  expect_error(fit(renamed(c("a", "a"))), "unique")
  expect_error(fit(renamed(c("a", "pa"))), "Rename the layer\\(s\\) 'pa'")
  expect_error(fit(1), "SpatRaster")
  expect_error(fit(o = sf::st_drop_geometry(d$occ)), "sf object")
  expect_error(sdmApp_fit(env, d$occ, "other"), "column of 'occ'")
  counts <- d$occ
  counts$sp <- counts$sp * 3
  expect_error(fit(o = counts), "must only contain 0")
  counts$sp <- ifelse(d$occ$sp == 1, "yes", "no")
  expect_error(fit(o = counts), "must only contain 0")
  expect_error(fit(k = 1), "between 2")
  expect_error(fit(k = 500), "between 2")
  constant <- env
  constant[["b"]] <- 1
  names(constant) <- names(env)
  expect_error(fit(constant), "same value at every point: b")
})

test_that("presences can be logical, factors or in another projection", {
  skip_if_not_installed("dismo")
  d <- toy_data()
  env <- d$env[[1:2]]
  expected <- sdmApp_fit(env, d$occ, "sp", k = 3)$fold_metrics
  coded <- d$occ
  coded$sp <- d$occ$sp == 1
  expect_equal(sdmApp_fit(env, coded, "sp", k = 3)$fold_metrics, expected)
  coded$sp <- factor(d$occ$sp)
  expect_equal(sdmApp_fit(env, coded, "sp", k = 3)$fold_metrics, expected)
  utm <- sf::st_transform(d$occ, 32631)
  expect_no_warning(fit <- sdmApp_fit(env, utm, "sp", k = 3))
  expect_equal(fit$fold_metrics, expected)
  expect_true(fit$cv$lonlat)
})
