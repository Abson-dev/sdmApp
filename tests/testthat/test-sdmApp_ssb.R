test_that("spatial sorting bias compares test presences and absences", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
    k = 3, uncertainty = FALSE
  )
  ssb <- sdmApp_ssb(fit)
  expect_identical(names(ssb), c(
    "fold", "presence_distance", "absence_distance", "ssb"
  ))
  expect_equal(nrow(ssb), 3)
  expect_equal(ssb$ssb, ssb$presence_distance / ssb$absence_distance)
  expect_true(all(ssb$ssb > 0))

  # Same distances as dismo::ssb() (which uses a sphere rather than the
  # WGS84 ellipsoid, hence the tolerance).
  xy <- fit$cv$coords
  pa <- fit$data$pa
  test <- fit$cv$folds == 1
  d <- dismo::ssb(
    p = xy[test & pa == 1, ], a = xy[test & pa == 0, ],
    reference = xy[!test & pa == 1, ], lonlat = TRUE
  )
  expect_equal(ssb$presence_distance[1], unname(d[1, 1]), tolerance = 0.01)
  expect_equal(ssb$absence_distance[1], unname(d[1, 2]), tolerance = 0.01)
})

test_that("presences clustered near the training data show sorting bias", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  # Presences in two tight clusters, absences spread over the area: random
  # folds put test presences right next to training presences.
  set.seed(1)
  pres <- rbind(
    cbind(stats::rnorm(60, 0, 0.01), stats::rnorm(60, 0, 0.01)),
    cbind(stats::rnorm(60, 1, 0.01), stats::rnorm(60, 1, 0.01))
  )
  abs <- cbind(stats::runif(240, -1, 2), stats::runif(240, -1, 2))
  fit <- structure(list(
    data = data.frame(pa = c(rep(1, 120), rep(0, 240))),
    cv = list(
      coords = rbind(pres, abs), lonlat = FALSE,
      folds = sample(rep(1:3, length.out = 360))
    )
  ), class = "sdmApp_fit")
  expect_true(all(sdmApp_ssb(fit)$ssb < 0.1))
})

test_that("sdmApp_ssb validates its input", {
  expect_error(sdmApp_ssb(list()), "sdmApp_fit")
  expect_error(
    sdmApp_ssb(structure(list(cv = list()), class = "sdmApp_fit")),
    "Refit the model"
  )
})
