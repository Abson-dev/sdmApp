test_that("sdmApp_TimesRasters masks probabilities by presence", {
  skip_if_not_installed("raster")

  r <- raster::raster(system.file("extdata", "AETI.tif", package = "sdmApp"))
  pa <- r > raster::cellStats(r, stat = "mean", na.rm = TRUE)
  prob <- r / raster::maxValue(r)
  names(prob) <- "probability of occurrence"

  z <- sdmApp_TimesRasters(prob, pa)

  expect_s4_class(z, "RasterLayer")
  expect_identical(names(z), names(prob))
  # absence cells (pa == 0) must be zero in the masked output
  masked <- raster::values(z)[raster::values(pa) == 0]
  expect_true(all(masked == 0 | is.na(masked)))
})

test_that("sdmApp_TimesRasters gives the same result with terra", {
  skip_if_not_installed("raster")
  path <- system.file("extdata", "AETI.tif", package = "sdmApp")
  r <- terra::rast(path)
  z <- sdmApp_TimesRasters(r, r > 4000)
  expect_s4_class(z, "SpatRaster")
  expect_identical(names(z), names(r))
  old <- raster::raster(path)
  old <- sdmApp_TimesRasters(old, old > 4000)
  expect_equal(terra::values(z)[, 1], raster::values(old))
  expect_error(sdmApp_TimesRasters(r, terra::aggregate(r)), "same extent")
})

test_that("sdmApp_TimesRasters rejects non-raster input", {
  expect_error(sdmApp_TimesRasters(1, 2), "Raster")
})

test_that("sdmApp_TimesRasters rejects rasters with different geometry", {
  skip_if_not_installed("raster")
  r <- raster::raster(system.file("extdata", "AETI.tif", package = "sdmApp"))
  smaller <- raster::crop(r, raster::extent(r, 1, 10, 1, 10))
  expect_error(sdmApp_TimesRasters(r, smaller > 0), "same extent")
})

test_that("sdmApp_TimesRasters rejects mixing raster and terra objects", {
  skip_if_not_installed("raster")
  r <- raster::raster(system.file("extdata", "AETI.tif", package = "sdmApp"))
  expect_error(sdmApp_TimesRasters(r, terra::rast(r)), "both")
})
