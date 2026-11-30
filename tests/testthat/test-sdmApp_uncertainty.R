test_that("weighted_sd is the spread of a weighted average", {
  r <- terra::rast(nrows = 2, ncols = 2, vals = 0)
  layers <- list(r, r + 2, r + 4)
  # Equal weights: population SD of 0, 2, 4.
  expect_equal(
    unname(terra::values(sdmApp:::weighted_sd(layers))[1, 1]), sqrt(8 / 3)
  )
  # All the weight on one map: no spread.
  expect_equal(
    unname(terra::values(sdmApp:::weighted_sd(layers, c(0, 1, 0)))[1, 1]), 0
  )
  # Weights are normalised.
  expect_equal(
    terra::values(sdmApp:::weighted_sd(layers, c(2, 2, 2))),
    terra::values(sdmApp:::weighted_sd(layers))
  )
  share <- sdmApp:::weighted_share(list(r == 0, r == 1), c(3, 1))
  expect_equal(unname(terra::values(share)[1, 1]), 0.75)
})

test_that("fits, ensembles and projections map their uncertainty", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  glm <- sdmApp_fit(env[[c("bio1", "bio12")]], occ, "Faidherbia.albida",
    method = "glm", k = 3
  )
  sd_glm <- glm$uncertainty
  expect_s4_class(sd_glm, "SpatRaster")
  expect_true(terra::compareGeom(sd_glm, glm$prediction))
  expect_true(all(terra::values(sd_glm) >= 0, na.rm = TRUE))
  # The spread of the fold models matches a direct computation.
  folds <- lapply(glm$models, function(m) {
    terra::predict(env[[c("bio1", "bio12")]], m,
      fun = sdmApp:::predict_sdm, na.rm = TRUE
    )
  })
  direct <- terra::app(terra::rast(folds), function(v) {
    sqrt(mean((v - mean(v))^2))
  })
  expect_equal(
    as.vector(terra::values(sd_glm)), as.vector(terra::values(direct))
  )
  no_sd <- sdmApp_fit(env[["bio1"]], occ, "Faidherbia.albida",
    method = "glm", k = 2, uncertainty = FALSE
  )
  expect_null(no_sd$uncertainty)

  bioclim <- sdmApp_fit(env[[c("bio12", "Elev")]], occ, "Faidherbia.albida",
    method = "bioclim", k = 3
  )
  ens <- sdmApp_ensemble(list(glm, bioclim), weight = "equal", min_auc = 0)
  agreement <- terra::values(ens$agreement)
  expect_true(all(agreement %in% c(0, 0.5, 1) | is.na(agreement)))
  expect_true(all(terra::values(ens$uncertainty) >= 0, na.rm = TRUE))
  # Two members: the SD is half the gap between their rescaled maps.
  gap <- abs(
    sdmApp:::rescale_to_map(glm$prediction, glm) -
      sdmApp:::rescale_to_map(bioclim$prediction, bioclim)
  )
  expect_equal(
    as.vector(terra::values(ens$uncertainty)),
    as.vector(terra::values(gap / 2))
  )

  # Projecting on the current layers reproduces the current maps.
  same <- sdmApp_project(ens, env)
  expect_equal(
    terra::values(same$uncertainty), terra::values(ens$uncertainty)
  )
  expect_equal(terra::values(same$agreement), terra::values(ens$agreement))
  proj <- sdmApp_project(glm, env)
  expect_equal(terra::values(proj$uncertainty), terra::values(sd_glm))
  expect_null(sdmApp_project(glm, env, uncertainty = FALSE)$uncertainty)
})

test_that("the interface maps uncertainty and agreement", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  glm <- sdmApp_fit(env[[c("bio1", "bio12")]], occ, "Faidherbia.albida",
    method = "glm", k = 2
  )
  rf <- sdmApp_fit(env[[c("bio1", "bio12")]], occ, "Faidherbia.albida",
    method = "bioclim", k = 2
  )
  ens <- sdmApp_ensemble(list(glm, rf), weight = "equal", min_auc = 0)
  expect_drawable(h$plot_sdm_map(glm, "uncertainty"))
  expect_drawable(h$plot_sdm_map(ens, "agreement"))
  expect_error(h$sdm_map_raster(glm, "agreement"), "not available")
  proj <- sdmApp_project(ens, env)
  choices <- h$projection_choices(proj)
  expect_true(all(c("uncertainty", "agreement") %in% choices))
  expect_drawable(h$plot_projection(proj, "uncertainty"))
})
