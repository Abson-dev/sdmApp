# The download functions with simulated responses from GBIF and WorldClim:
# no internet connection is needed. A test in test-app-helpers.R uses the
# real services.

senegal <- c(-17.6, -11.3, 12.2, 16.8)

# A coarse global raster with the layer names of WorldClim files.
fake_bioclim <- function(prefix, n = 19) {
  r <- terra::rast(nrows = 180, ncols = 360, nlyrs = n)
  terra::values(r) <- rep(seq_len(n), each = terra::ncell(r))
  names(r) <- paste0(prefix, seq_len(n))
  r
}

test_that("sdmApp_gbif asks for the right records and cleans them", {
  skip_if_not_installed("rgbif")
  asked <- NULL
  local_mocked_bindings(
    occ_data = function(...) {
      asked <<- list(...)
      list(data = data.frame(
        decimalLongitude = c(-16.5, -16.5, -15.2, 0, NA),
        decimalLatitude = c(14.5, 14.5, 13.1, 0, 14)
      ))
    },
    .package = "rgbif"
  )
  occ <- sdmApp_gbif("Faidherbia albida", senegal, limit = 50)

  # Duplicates, missing coordinates and (0, 0) are removed.
  expect_equal(occ$lon, c(-16.5, -15.2))
  expect_equal(occ$lat, c(14.5, 13.1))
  expect_identical(asked$scientificName, "Faidherbia albida")
  expect_identical(asked$decimalLongitude, "-17.600000,-11.300000")
  expect_identical(asked$decimalLatitude, "12.200000,16.800000")
  expect_equal(asked$limit, 50)
  expect_true(asked$hasCoordinate)
  expect_false(asked$hasGeospatialIssue)
})

test_that("sdmApp_gbif explains when there is no record", {
  skip_if_not_installed("rgbif")
  local_mocked_bindings(
    occ_data = function(...) list(data = NULL), .package = "rgbif"
  )
  expect_error(sdmApp_gbif("Nomen nudum", senegal), "no georeferenced")
})

test_that("sdmApp_worldclim crops and names the layers", {
  skip_if_not_installed("geodata")
  asked <- NULL
  local_mocked_bindings(
    worldclim_global = function(...) {
      asked <<- list(...)
      fake_bioclim("wc2.1_10m_bio_")
    },
    .package = "geodata"
  )
  dir <- file.path(tempfile("sdmApp-worldclim"), "climate")
  on.exit(unlink(dirname(dir), recursive = TRUE), add = TRUE)
  r <- sdmApp_worldclim(senegal, res = 5, path = dir)

  expect_identical(names(r), paste0("bio", 1:19))
  expect_equal(as.vector(terra::ext(r)), c(-18, -11, 12, 17),
    ignore_attr = TRUE
  )
  expect_equal(unique(terra::values(r[["bio12"]])[, 1]), 12)
  expect_identical(asked[c("var", "res", "path")], list(
    var = "bio", res = 5, path = dir
  ))
  expect_true(dir.exists(dir))
})

test_that("sdmApp_cmip6 passes the scenario and matches the template", {
  skip_if_not_installed("geodata")
  asked <- NULL
  local_mocked_bindings(
    cmip6_world = function(...) {
      asked <<- list(...)
      fake_bioclim("bio0")[[1:9]]
    },
    .package = "geodata"
  )
  future <- function(...) {
    sdmApp_cmip6(senegal,
      model = "MIROC6", ssp = "245", time = "2041-2060", path = tempdir(), ...
    )
  }
  expect_identical(names(future()), paste0("bio", 1:9))
  expect_identical(
    asked[c("model", "ssp", "time", "var")],
    list(model = "MIROC6", ssp = "245", time = "2041-2060", var = "bioc")
  )

  # Resampled onto a template with another grid, not onto another CRS.
  template <- terra::rast(terra::ext(-17, -12, 13, 16), res = 0.5)
  expect_true(terra::compareGeom(future(template = template), template))
  utm <- terra::rast(terra::ext(0, 10, 0, 10), crs = "EPSG:32628")
  expect_equal(terra::res(future(template = utm)), c(1, 1))
})

test_that("a failed download gives a clear error", {
  skip_if_not_installed("geodata")
  local_mocked_bindings(
    worldclim_global = function(...) NULL,
    cmip6_world = function(...) NULL,
    .package = "geodata"
  )
  expect_error(sdmApp_worldclim(senegal, path = tempdir()), "download failed")
  expect_error(
    sdmApp_cmip6(senegal, "MIROC6", "245", "2041-2060", path = tempdir()),
    "download failed"
  )
})
