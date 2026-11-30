niakhar_sf <- function(crs = 4326) {
  occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
    package = "sdmApp"
  ))
  pts <- sf::st_as_sf(occ, coords = c("X_WGS84", "Y_WGS84"), crs = 4326)
  sf::st_transform(pts, crs)
}

test_that("no two kept presences are closer than the distance", {
  pts <- niakhar_sf()
  out <- sdmApp_thin(pts, distance = 1, column = "Faidherbia.albida")
  pres <- out[out$Faidherbia.albida == 1, ]
  d <- sf::st_distance(pres)
  diag(d) <- Inf
  expect_gte(min(as.numeric(d)), 1000)
  # Absences are all kept.
  expect_equal(
    sum(out$Faidherbia.albida == 0), sum(pts$Faidherbia.albida == 0)
  )
  expect_equal(attr(out, "thinned"), nrow(pts) - nrow(out))
})

test_that("thinning keeps as many records as spThin's best replicate", {
  # spThin 0.2.0, thin.par = 1 and 2, reps = 10, on the Niakhar presences:
  # 169-170 and 64-65 records kept.
  pts <- niakhar_sf()
  pres <- pts[pts$Faidherbia.albida == 1, ]
  expect_gte(nrow(sdmApp_thin(pres, 1)), 169)
  expect_gte(nrow(sdmApp_thin(pres, 2)), 64)
})

test_that("thinning is reproducible and leaves the RNG untouched", {
  pts <- niakhar_sf()[1:500, ]
  set.seed(3)
  before <- .Random.seed
  a <- sdmApp_thin(pts, 0.5)
  expect_identical(.Random.seed, before)
  expect_identical(sdmApp_thin(pts, 0.5), a)
})

test_that("projected coordinates in metres give the same distances", {
  pts <- niakhar_sf()[1:800, ]
  utm <- sdmApp_thin(sf::st_transform(pts, 32628), 1)
  d <- sf::st_distance(utm)
  diag(d) <- Inf
  expect_gte(min(as.numeric(d)), 1000)
})

test_that("a zero distance or a single record keeps everything", {
  pts <- niakhar_sf()[1:50, ]
  expect_equal(nrow(sdmApp_thin(pts, 0)), 50)
  expect_equal(nrow(sdmApp_thin(pts[1, ], 10)), 1)
  expect_equal(attr(sdmApp_thin(pts, 0), "thinned"), 0)
})

test_that("sdmApp_thin validates its inputs", {
  pts <- niakhar_sf()[1:10, ]
  expect_error(sdmApp_thin(data.frame(x = 1), 1), "sf object")
  expect_error(sdmApp_thin(pts, -1), "non-negative")
  expect_error(sdmApp_thin(pts, c(1, 2)), "single")
  expect_error(sdmApp_thin(pts, 1, column = "nope"), "'nope'")
  expect_error(sdmApp_thin(sf::st_set_crs(pts, NA), 1), "reference system")
  expect_error(
    sdmApp_thin(sf::st_transform(pts, "+proj=utm +zone=28 +units=ft"), 1),
    "metres"
  )
})
