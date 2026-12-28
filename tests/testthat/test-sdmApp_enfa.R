niakhar_env <- function(layers = c("bio1", "bio12", "Elev", "CLYPPT")) {
  terra::rast(system.file("extdata", paste0(layers, ".tif"),
    package = "sdmApp"
  ))
}

niakhar_presence <- function(species = "Faidherbia.albida") {
  occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
    package = "sdmApp"
  ))
  occ[occ[[species]] == 1, c("X_WGS84", "Y_WGS84")]
}

test_that("sdmApp_enfa reproduces CENFA::enfa() results", {
  # Reference values computed with CENFA 1.1.2 (CENFA::enfa() on the same
  # layers, with the presences as a SpatialPointsDataFrame).
  enfa <- sdmApp_enfa(niakhar_env(), niakhar_presence())

  expect_equal(enfa$marginality, 0.219805109447522, tolerance = 1e-10)
  expect_equal(enfa$specialization, 1.0500448754603, tolerance = 1e-10)
  expect_equal(unname(enfa$sf),
    c(1.20316192228337, 1.2351310216825, 1.06894816951255, 0.903135848443362),
    tolerance = 1e-10
  )
  expect_equal(unname(enfa$marginality_vector),
    c(
      -0.0403011541616888, 0.120285369278406, -0.100246267362989,
      -0.148903387905778
    ),
    tolerance = 1e-10
  )
  # Eigenvectors are defined up to their sign.
  expect_equal(unname(abs(enfa$co[, "Spec1"])),
    c(
      0.377400892670747, 0.575881042264869, 0.715445932552851,
      0.118603157482559
    ),
    tolerance = 1e-10
  )
  expect_identical(enfa$n_significant, 3L)
  expect_identical(enfa$n_presence_cells, 722L)
})

test_that("sdmApp_enfa satisfies the ENFA identities", {
  enfa <- sdmApp_enfa(niakhar_env(), niakhar_presence())

  expect_s3_class(enfa, "sdmApp_enfa")
  expect_identical(colnames(enfa$co), c("Marg", "Spec1", "Spec2", "Spec3"))
  expect_identical(rownames(enfa$co), c("bio1", "bio12", "Elev", "CLYPPT"))
  # Marginality is the norm of the marginality vector, which is the first
  # column of the coefficients.
  expect_equal(enfa$marginality, sqrt(sum(enfa$marginality_vector^2)))
  expect_equal(enfa$co[, "Marg"], enfa$marginality_vector)
  # Specialization coefficients are unit vectors.
  expect_equal(unname(colSums(enfa$co[, -1]^2)), rep(1, 3))
  expect_equal(sum(enfa$sf_prop), 1)
  expect_equal(enfa$specialization, sqrt(mean(enfa$sf)))
  # The global covariance of standardised layers is a correlation matrix.
  expect_equal(unname(diag(enfa$global_cov)), rep(1, 4))
  expect_equal(nrow(enfa$species_scores), enfa$n_presence_cells)
})

test_that("sdmApp_enfa accepts several presence and raster formats", {
  env <- niakhar_env(c("bio1", "bio12", "Elev"))
  xy <- niakhar_presence()
  pts <- sf::st_as_sf(xy, coords = 1:2, crs = terra::crs(env))
  ref <- sdmApp_enfa(env, xy)

  expect_equal(sdmApp_enfa(env, pts)$sf, ref$sf)
  expect_equal(sdmApp_enfa(env, terra::vect(pts))$sf, ref$sf)
  expect_equal(sdmApp_enfa(env, as.matrix(xy))$sf, ref$sf)
  skip_if_not_installed("raster")
  expect_equal(sdmApp_enfa(raster::stack(env), xy)$sf, ref$sf)

  # Points in another CRS are reprojected.
  pts_utm <- sf::st_transform(pts, 32628)
  expect_equal(sdmApp_enfa(env, pts_utm)$marginality, ref$marginality,
    tolerance = 1e-6
  )
})

test_that("several presences in one cell count once", {
  env <- niakhar_env(c("bio1", "bio12", "Elev"))
  xy <- niakhar_presence()
  expect_equal(
    sdmApp_enfa(env, rbind(xy, xy))$sf,
    sdmApp_enfa(env, xy)$sf
  )
})

test_that("sdmApp_enfa validates its inputs", {
  env <- niakhar_env(c("bio1", "bio12"))
  xy <- niakhar_presence()

  expect_error(sdmApp_enfa(1:3, xy), "SpatRaster")
  expect_error(sdmApp_enfa(env[[1]], xy), "at least two layers")
  expect_error(sdmApp_enfa(env, xy[1:2, ]), "more presence cells")
  expect_error(sdmApp_enfa(env, "a"), "presence")
  expect_error(sdmApp_enfa(env, xy[, 1, drop = FALSE]), "two columns")

  flat <- c(env, terra::init(env[[1]], 5))
  names(flat)[3] <- "flat"
  expect_error(sdmApp_enfa(flat, xy), "must vary")
})

test_that("the broken-stick rule counts dominant eigenvalues", {
  # Expected shares for 4 values: 0.521, 0.271, 0.146, 0.0625.
  expect_identical(sdmApp_broken_stick(c(0.6, 0.3, 0.05, 0.05)), 2L)
  # CENFA's convention counts every value above its expectation...
  expect_identical(sdmApp_broken_stick(c(10, 1, 1, 1)), 2L)
  expect_identical(sdmApp_broken_stick(c(1, 1, 1, 1)), 2L)
  # ...Jackson's sequential rule stops at the first failure.
  expect_identical(sdmApp_broken_stick(c(10, 1, 1, 1), sequential = TRUE), 1L)
  expect_identical(sdmApp_broken_stick(c(1, 1, 1, 1), sequential = TRUE), 0L)
  expect_identical(sdmApp_broken_stick(c(4, 1), sequential = TRUE), 1L)
  expect_identical(sdmApp_broken_stick(1, sequential = TRUE), 0L)
  expect_error(sdmApp_broken_stick(character()), "numeric")
})

test_that("sdmApp_enfa_plot draws a biplot", {
  enfa <- sdmApp_enfa(niakhar_env(), niakhar_presence())

  p <- sdmApp_enfa_plot(enfa)
  expect_s3_class(p, "ggplot")
  expect_no_error(ggplot2::ggplot_build(p))
  expect_identical(p$labels$x, "Marg")
  expect_identical(sdmApp_enfa_plot(enfa, yax = 3)$labels$y, "Spec2")
  expect_no_error(ggplot2::ggplot_build(sdmApp_enfa_plot(enfa, p = 1)))

  expect_error(sdmApp_enfa_plot(list()), "sdmApp_enfa")
  expect_error(sdmApp_enfa_plot(enfa, yax = 9), "between 1 and 4")
  expect_error(sdmApp_enfa_plot(enfa, xax = 2, yax = 2), "different")
  expect_error(sdmApp_enfa_plot(enfa, p = 0), "p")
})

test_that("print.sdmApp_enfa summarises the analysis", {
  enfa <- sdmApp_enfa(niakhar_env(), niakhar_presence())
  expect_output(print(enfa), "Marginality")
  expect_output(print(enfa), "Spec1")
})
