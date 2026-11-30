extdata_rast <- function(layers) {
  terra::rast(system.file("extdata", paste0(layers, ".tif"),
    package = "sdmApp"
  ))
}

complete_values <- function(env) {
  v <- as.data.frame(terra::values(env))
  v[stats::complete.cases(v), , drop = FALSE]
}

# TSS -------------------------------------------------------------------------

test_that("sdmApp_tss finds the threshold maximising the TSS", {
  # Perfect separation: TSS = 1.
  perfect <- sdmApp_tss(presence = c(0.8, 0.9, 1), absence = c(0.1, 0.2, 0.3))
  expect_equal(perfect$tss, 1)
  expect_equal(perfect$sensitivity, 1)
  expect_equal(perfect$specificity, 1)
  expect_true(perfect$threshold > 0.3 && perfect$threshold <= 0.8)

  # Hand-computed case: at threshold 0.5, sensitivity 2/3 and specificity
  # 3/3, TSS 2/3.
  r <- sdmApp_tss(presence = c(0.2, 0.5, 0.9), absence = c(0.1, 0.3, 0.4))
  expect_equal(r$tss, 2 / 3)
  expect_equal(r$threshold, 0.5)
})

test_that("sdmApp_tss matches the maximum TSS of dismo::evaluate()", {
  skip_if_not_installed("dismo")
  set.seed(2)
  p <- runif(80, 0.3, 1)
  a <- runif(300, 0, 0.7)
  ev <- dismo::evaluate(p = p, a = a)
  expect_equal(sdmApp_tss(p, a)$tss, max(ev@TPR + ev@TNR - 1))
})

test_that("sdmApp_tss validates its inputs", {
  expect_error(sdmApp_tss(numeric(), 1), "at least one")
  expect_error(sdmApp_tss(1, NA), "at least one")
})

# Boyce -----------------------------------------------------------------------

test_that("sdmApp_boyce reproduces ecospat::ecospat.boyce()", {
  # Reference value from ecospat 4.1.4 (rounded there to 3 decimals).
  set.seed(42)
  area <- stats::rbeta(2000, 2, 2)
  pres <- sample(area, 150, prob = area^2)
  b <- sdmApp_boyce(area, pres)
  expect_equal(b$boyce, 0.973, tolerance = 5e-4)
  expect_length(b$pe_ratio, length(b$suitability))
})

test_that("the Boyce index separates good, random and inverse models", {
  set.seed(1)
  area <- stats::runif(5000)
  expect_gt(sdmApp_boyce(area, sample(area, 300, prob = area^3))$boyce, 0.9)
  expect_lt(abs(sdmApp_boyce(area, sample(area, 300))$boyce), 0.5)
  inverse <- sample(area, 300, prob = (1 - area)^3)
  expect_lt(sdmApp_boyce(area, inverse)$boyce, -0.9)
})

test_that("sdmApp_boyce accepts a raster and coordinates", {
  r <- extdata_rast("bio1")
  occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
    package = "sdmApp"
  ))
  xy <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
  from_raster <- sdmApp_boyce(r, xy)$boyce
  from_values <- sdmApp_boyce(
    as.numeric(terra::values(r, na.rm = TRUE)),
    terra::extract(r, as.matrix(xy))[, 1]
  )$boyce
  expect_equal(from_raster, from_values)
  expect_error(sdmApp_boyce(1, 1), "at least two")
})

# VIF -------------------------------------------------------------------------

test_that("sdmApp_vif reproduces usdm::vif() and usdm::vifstep()", {
  # Reference values from usdm 2.1.7 on the same cells.
  v <- complete_values(extdata_rast(c("bio1", "bio5", "bio6", "bio12", "Elev")))
  smp <- v[seq(1, nrow(v), by = 4), ]

  res <- sdmApp_vif(smp, threshold = 10)
  expect_equal(res$vif,
    c(
      15.8552789612499, 12.4464500639691, 14.3418081350668,
      5.36575617685325, 2.81730413111963
    ),
    tolerance = 1e-8
  )
  # vifstep(th = 10) excludes bio1 only.
  expect_identical(res$variable[!res$keep], "bio1")
  expect_identical(res$removed_at_step[res$variable == "bio1"], 1L)
  expect_true(all(res$vif_selected[res$keep] <= 10))
  expect_true(all(is.na(res$vif_selected[!res$keep])))
})

test_that("sdmApp_vif handles rasters, perfect collinearity and thresholds", {
  env <- extdata_rast(c("bio1", "bio12", "Elev"))
  res <- sdmApp_vif(env, size = 2000)
  expect_identical(res$variable, names(env))
  expect_true(all(res$vif >= 1))

  df <- data.frame(a = stats::rnorm(100), b = stats::rnorm(100))
  df$c <- df$a + df$b
  res <- sdmApp_vif(df)
  expect_true(all(is.infinite(res$vif)))
  expect_identical(sum(res$keep), 2L)

  # A very high threshold keeps everything.
  expect_true(all(sdmApp_vif(env, threshold = 1e6, size = 2000)$keep))
  expect_error(sdmApp_vif(1:3), "SpatRaster")
  expect_error(sdmApp_vif(env[[1]]), "two predictors")
  expect_error(sdmApp_vif(env, threshold = 0.5), "threshold")
})

# MESS ------------------------------------------------------------------------

test_that("sdmApp_mess reproduces dismo::mess()", {
  # Reference values from dismo 1.3-16 for cells 1, 500, 4000 and 8000.
  env <- extdata_rast(c("bio1", "bio12"))
  v <- complete_values(env)
  ref <- v[seq(1, nrow(v), by = 40), ]
  ref <- ref[ref$bio1 < stats::median(ref$bio1), ]

  m <- sdmApp_mess(env, ref)
  expect_identical(names(m), "mess")
  expect_equal(terra::values(m)[c(1, 500, 4000, 8000)],
    c(3.77358490566038, 7.54716981132075, 41.5094339622642, 11.3207547169811),
    tolerance = 1e-10
  )
  # Half of the bio1 range is outside the reference: negative MESS there.
  expect_true(any(terra::values(m) < 0, na.rm = TRUE))
})

test_that("sdmApp_mess returns per-predictor similarity and validates", {
  env <- extdata_rast(c("bio1", "bio12"))
  ref <- complete_values(env)
  full <- sdmApp_mess(env, ref, full = TRUE)
  expect_identical(names(full), c("mess", "bio1", "bio12"))
  # Every cell lies within the reference range: no negative values.
  expect_true(all(terra::values(full$mess) >= 0, na.rm = TRUE))

  expect_error(sdmApp_mess(1, ref), "SpatRaster")
  expect_error(sdmApp_mess(env, ref["bio1"]), "bio12")
})
