test_that("environmental layers are read into a named SpatRaster", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()

  env <- small_env(h)
  expect_s4_class(env, "SpatRaster")
  expect_identical(names(env), c("bio1", "bio12", "Elev"))
  expect_error(sdmApp_read_layers(character()), "No raster")
})

test_that("layers with a different geometry are aligned on the first one", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  coarse <- terra::aggregate(terra::rast(extdata("bio12.tif")), 3)
  path <- tempfile(fileext = ".tif")
  terra::writeRaster(coarse, path)

  env <- sdmApp_read_layers(c(extdata("bio1.tif"), path))
  expect_true(terra::compareGeom(env[[1]], env[[2]]))
})

test_that("categorical layers become factors", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  env <- sdmApp_read_layers(extdata(c("bio1.tif", "Elev.tif")),
    categorical = "Elev"
  )
  expect_true(terra::is.factor(env)[[2]])
  expect_false(terra::is.factor(env)[[1]])
  expect_drawable(h$plot_env_layer(env[["Elev"]]))
})

test_that("occurrence files are read with syntactic column names", {
  h <- app_helpers()
  df <- h$read_occurrences(extdata("Niakhar.csv"), "text", sep = ";", dec = ",")
  expect_true("Faidherbia.albida" %in% names(df))
  expect_type(df$X_WGS84, "double")

  skip_if_not_installed("readxl")
  xl <- h$read_occurrences(extdata("Niakhar.xlsx"), "Excel")
  expect_equal(nrow(xl), nrow(df))
})

test_that("the occurrence file type is inferred from the extension", {
  h <- app_helpers()
  expect_identical(h$occurrence_type("a/b.CSV"), "text")
  expect_identical(h$occurrence_type("b.xlsx"), "Excel")
  expect_identical(h$occurrence_type("b.sav"), "SPSS")
  expect_identical(h$occurrence_type("b.dta"), "Stata")
  expect_identical(h$occurrence_type("b.sas7bdat"), "SAS")
  expect_error(h$occurrence_type("b.json"), "Unsupported")
})

test_that("occ_as_sf validates columns and presence/absence values", {
  h <- app_helpers()
  df <- data.frame(x = c(1, 2, NA), y = c(1, 2, 3), sp = c(1, 0, 1))

  occ <- sdmApp_occurrences(df, "x", "y", "sp", 4326)
  expect_s3_class(occ, "sf")
  expect_equal(nrow(occ), 2) # the row with a missing coordinate is dropped
  expect_error(sdmApp_occurrences(df, "x", "y", "nope", 4326), "'nope'")
  df$sp <- c(1, 2, 0)
  expect_error(sdmApp_occurrences(df, "x", "y", "sp", 4326), "0")
})

test_that("summaries describe the loaded data", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  env <- small_env(h)

  s <- h$env_summary(env)
  expect_identical(s$Layer, names(env))
  expect_true(all(s$Minimum <= s$Maximum))
  expect_match(h$env_description(env), "3 layer")

  o <- h$occ_summary(data.frame(a = c(1, 2, NA), b = c("x", "y", "y")))
  expect_equal(o$Missing, c(1L, 0L))
  expect_true(is.na(o$Minimum[2]))
})

test_that("correlation is computed between layers", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  m <- h$correlation_matrix(small_env(h))
  expect_equal(dim(m), c(3L, 3L))
  expect_equal(unname(diag(m)), c(1, 1, 1))
})

test_that("sdmApp_fit fits, evaluates and maps a model", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "glm", k = 3)
  expect_length(fit$auc, 3)
  expect_true(all(fit$auc >= 0 & fit$auc <= 1))
  expect_s3_class(fit$model, "glm")
  expect_s4_class(fit$prediction, "SpatRaster")

  # GLM predictions are probabilities, not log-odds.
  rng <- terra::minmax(fit$prediction)
  expect_true(rng[1] >= 0 && rng[2] <= 1)

  # Absence cells of the presence/absence map are zero in the masked map.
  pa <- terra::values(fit$presence_absence)
  masked <- terra::values(fit$presence_probability)
  expect_true(all(masked[pa == 0 & !is.na(pa)] == 0))

  expect_drawable(h$plot_sdm_map(fit, "presence_absence"))
  expect_drawable(h$plot_response_curves(fit))
  expect_drawable(h$plot_variable_importance(fit))
})

test_that("the cross-validation folds keep training and test data apart", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  # Fold ids given explicitly (as spatial blocking does) are honoured.
  ids <- rep_len(1:2, nrow(occ))
  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "bioclim",
    fold_ids = ids
  )
  expect_length(fit$auc, 2)
  expect_error(
    sdmApp_fit(env, occ, "Faidherbia.albida",
      method = "bioclim", fold_ids = 1:3
    ),
    "one entry per occurrence"
  )
})

test_that("every modelling method can be fitted", {
  skip_on_cran()
  methods <- c(
    bioclim = "dismo", domain = "dismo", mahal = "dismo",
    rf = "randomForest", svm = "kernlab", maxent = "rJava",
    maxnet = "maxnet", brt = "gbm"
  )
  h <- app_helpers()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  env <- small_env(h)
  occ <- small_occ(h, env, n = 300)

  for (m in names(methods)) {
    if (!requireNamespace(methods[[m]], quietly = TRUE)) next
    fit <- tryCatch(
      sdmApp_fit(env, occ, "Faidherbia.albida", method = m, k = 2),
      error = function(e) {
        # MaxEnt also needs a working Java installation.
        if (m == "maxent") {
          skip(paste("MaxEnt unavailable:", conditionMessage(e)))
        }
        stop(e)
      }
    )
    expect_s4_class(fit$prediction, "SpatRaster")
    rng <- terra::minmax(fit$prediction)
    if (m %in% c("maxnet", "brt")) {
      expect_true(rng[1] >= 0 && rng[2] <= 1)
    }
    expect_drawable(h$plot_variable_importance(fit))
  }
})

test_that("a missing modelling package gives an actionable error", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  methods <- sdmApp_methods()
  methods$package[methods$id == "brt"] <- "notAnInstalledPackage"
  local_mocked_bindings(sdmApp_methods = function() methods)
  expect_error(
    sdmApp_fit(env, occ, "Faidherbia.albida", method = "brt", k = 2),
    'install.packages("notAnInstalledPackage")',
    fixed = TRUE
  )
})

test_that("maxnet feature classes follow MaxEnt's auto features", {
  h <- app_helpers()
  classes <- function(n) sdmApp:::maxnet_classes(data.frame(pa = rep(1, n)))
  expect_identical(classes(5), "l")
  expect_identical(classes(12), "lq")
  expect_identical(classes(40), "lqh")
})

test_that("permutation importance ranks the predictors a model uses", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  set.seed(1)
  n <- 400
  dat <- data.frame(a = stats::rnorm(n), b = stats::rnorm(n))
  dat$pa <- stats::rbinom(n, 1, stats::plogis(3 * dat$a))
  fit <- list(
    method = "glm", predictors = c("a", "b"), data = dat,
    model = stats::glm(pa ~ a, data = dat, family = stats::binomial())
  )
  imp <- sdmApp_importance(fit)
  expect_identical(imp$variable, c("a", "b"))
  # b is not in the model: shuffling it changes nothing.
  expect_equal(imp$importance[[2]], 0)
  expect_gt(imp$importance[[1]], 0.5)
  expect_equal(sum(imp$percent), 100)
  # Reproducible.
  expect_identical(sdmApp_importance(fit), imp)
})

test_that("ensembles have response curves and importance", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  fits <- list(
    sdmApp_fit(env[[c("bio1", "bio12")]], occ,
      "Faidherbia.albida", method = "glm",
      k = 2
    ),
    sdmApp_fit(env[[c("bio12", "Elev")]], occ,
      "Faidherbia.albida", method = "bioclim",
      k = 2
    )
  )
  ens <- sdmApp_ensemble(fits, "equal", min_auc = 0)
  imp <- sdmApp_importance(ens)
  expect_setequal(imp$variable, c("bio1", "bio12", "Elev"))
  expect_true(all(imp$importance >= 0))
  expect_drawable(h$plot_response_curves(ens))
  expect_drawable(h$plot_variable_importance(ens))
})

test_that("thin_occurrences thins the presences of an occurrence table", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  occ <- h$read_occurrences(extdata("Niakhar.csv"), "text")
  occ <- occ[1:400, ]
  out <- h$thin_occurrences(occ, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
    "EPSG:4326",
    distance = 1
  )
  removed <- attr(out, "thinned")
  expect_gt(removed, 0)
  expect_equal(nrow(out), nrow(occ) - removed)
  expect_identical(names(out), names(occ))
  expect_equal(
    sum(out$Faidherbia.albida == 0), sum(occ$Faidherbia.albida == 0)
  )
  # Thinning twice removes nothing more.
  again <- h$thin_occurrences(out, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
    "EPSG:4326",
    distance = 1
  )
  expect_equal(attr(again, "thinned"), 0)
})

test_that("style_plot applies the aesthetics options", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  p <- h$plot_env_layer(small_env(h)[["bio1"]])

  styled <- h$style_plot(p, list(
    theme = "minimal", add_title = TRUE, title = "My title",
    label_axes = TRUE, lab_x = "X", lab_y = "Y",
    adj_leg = "Remove legend"
  ))
  expect_drawable(styled)
  expect_identical(styled$labels$title, "My title")
  expect_identical(styled$labels$x, "X")
  expect_identical(styled$theme$legend.position, "none")
})

test_that("save_plot writes png and pdf files", {
  h <- app_helpers()
  png_file <- h$save_plot(tempfile(fileext = ".png"), function() plot(1:3))
  pdf_file <- h$save_plot(tempfile(fileext = ".pdf"), function() plot(1:3),
    type = "pdf"
  )
  expect_gt(file.size(png_file), 0)
  expect_gt(file.size(pdf_file), 0)
})

test_that("cross-validation reports AUC, TSS and Boyce for every fold", {
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)

  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "glm", k = 3)
  m <- fit$fold_metrics
  expect_identical(names(m), c(
    "fold", "n_presence", "n_absence", "auc", "tss", "boyce"
  ))
  expect_equal(nrow(m), 3)
  expect_equal(sum(m$n_presence + m$n_absence), nrow(fit$data))
  expect_true(all(m$tss >= -1 & m$tss <= 1))
  expect_true(all(abs(m$boyce) <= 1, na.rm = TRUE))

  # Every point gets exactly one out-of-fold prediction.
  expect_false(anyNA(fit$oof$prediction))
  # The threshold maximises the TSS of the pooled out-of-fold predictions.
  pooled <- sdmApp::sdmApp_tss(
    fit$oof$prediction[fit$oof$pa == 1], fit$oof$prediction[fit$oof$pa == 0]
  )
  expect_equal(fit$threshold, pooled$threshold)
  # The final model is fitted on all the data.
  expect_equal(nrow(fit$model$data), nrow(fit$data))

  s <- h$metrics_summary(m)
  expect_identical(s$Metric, c("AUC", "TSS (max)", "Boyce index"))
  expect_equal(s$Mean[1], mean(m$auc))
})

test_that("ensembles weight models by their cross-validated skill", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  fits <- lapply(c("glm", "bioclim", "domain"), function(m) {
    sdmApp_fit(env, occ, "Faidherbia.albida", method = m, k = 3)
  })

  ens <- sdmApp_ensemble(fits, weight = "auc", min_auc = 0)
  expect_equal(sum(ens$weights$Weight), 1)
  mean_auc <- vapply(fits, function(f) mean(f$fold_metrics$auc), 0)
  expect_equal(ens$weights$Weight, mean_auc / sum(mean_auc))
  rng <- terra::minmax(ens$prediction)
  expect_true(rng[1] >= 0 && rng[2] <= 1 + 1e-9)
  expect_identical(ens$metrics$Metric, c("AUC", "TSS (max)", "Boyce index"))
  expect_drawable(h$plot_sdm_map(ens, "presence_absence"))

  equal <- sdmApp_ensemble(fits, weight = "equal", min_auc = 0)
  expect_equal(equal$weights$Weight, rep(1 / 3, 3))

  # Models below the AUC filter get no weight.
  worst <- which.min(mean_auc)
  filtered <- sdmApp_ensemble(fits, min_auc = sort(mean_auc)[2])
  expect_equal(filtered$weights$Weight[worst], 0)

  expect_error(sdmApp_ensemble(fits[1]), "at least two")
  expect_error(sdmApp_ensemble(fits, min_auc = 0.99), "at least two")
})

test_that("projections give suitability, MESS and range change", {
  skip_on_cran()
  skip_if_not(app_deps_available(c("terra", "dismo")))
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env)
  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "glm", k = 3)

  # Projecting on the current layers changes nothing.
  same <- sdmApp_project(fit, env)
  expect_equal(
    as.vector(terra::values(same$prediction)),
    as.vector(terra::values(fit$prediction))
  )
  expect_true(all(terra::values(same$change) == 0, na.rm = TRUE))
  rs <- same$range_summary
  expect_equal(rs$Value[rs$Measure == "Range change (%)"], 0)

  # A warmer climate outside the fitted range is flagged by the MESS.
  warmer <- env
  warmer[["bio1"]] <- warmer[["bio1"]] + 5
  proj <- sdmApp_project(fit, warmer)
  expect_true(all(terra::values(proj$mess) < 0, na.rm = TRUE))
  # The current layers are mostly within the fitted conditions.
  expect_lt(mean(terra::values(same$mess) < 0, na.rm = TRUE), 0.5)
  expect_setequal(
    unique(stats::na.omit(terra::values(proj$range_change))),
    intersect(0:3, unique(stats::na.omit(terra::values(proj$range_change))))
  )
  for (w in h$projection_choices(proj)) {
    expect_drawable(h$plot_projection(proj, w))
  }

  # Layers on another grid: projection without change maps.
  coarse <- terra::aggregate(env, 2)
  other <- sdmApp_project(fit, coarse)
  expect_null(other$change)
  expect_false("range_change" %in% h$projection_choices(other))

  missing <- env[[1:2]]
  expect_error(sdmApp_project(fit, missing), "lack predictor")
})

test_that("range_summary counts lost, gained and stable cells", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  current <- terra::rast(matrix(c(1, 1, 0, 0), 2))
  projected <- terra::rast(matrix(c(1, 0, 1, 0), 2))
  s <- sdmApp:::range_summary(current, projected)
  expect_equal(s$Value, c(2, 2, 1, 1, 1, 0))
})

test_that("range_summary and novel_percent weight cells by area", {
  skip_if_not(app_deps_available("terra"))
  # Two one-degree cells, at the equator and at 60 degrees north (about
  # half the size): the range moves from the first to the second.
  map <- function(values) {
    r <- terra::rast(
      nrows = 61, ncols = 1, xmin = 0, xmax = 1, ymin = 0, ymax = 61,
      crs = "EPSG:4326"
    )
    v <- rep(NA, 61)
    v[c(1, 61)] <- values
    terra::setValues(r, v)
  }
  s <- sdmApp:::range_summary(map(c(0, 1)), map(c(1, 0)))
  value <- function(m) s$Value[s$Measure == m]
  expect_equal(value("Range change (%)"), 0)
  # One degree squared at the equator is about 12,308 km2.
  expect_equal(value("Current range (km2)"), 12308, tolerance = 0.001)
  expect_equal(value("Lost (km2)"), value("Current range (km2)"))
  expect_equal(value("Gained (km2)"), value("Projected range (km2)"))
  expect_equal(value("Stable (km2)"), 0)
  ratio <- value("Projected range (km2)") / value("Current range (km2)")
  expect_gt(ratio, 0.48)
  expect_lt(ratio, 0.51)
  expect_equal(
    value("Range change (% of area)"), 100 * (ratio - 1),
    tolerance = 0.01
  )

  expect_equal(
    sdmApp:::novel_percent(map(c(-1, 1))), 100 * ratio / (1 + ratio),
    tolerance = 0.01
  )
  # Without a coordinate reference system, cells count equally.
  plain <- map(c(-1, 1))
  terra::crs(plain) <- ""
  expect_equal(sdmApp:::novel_percent(plain), 50)
  # An empty current range has no percentage.
  none <- sdmApp:::range_summary(map(c(0, 0)), map(c(1, 0)))
  expect_true(is.na(none$Value[none$Measure == "Range change (% of area)"]))
})

test_that("background points are added away from presence cells", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  env <- small_env(h)
  df <- h$read_occurrences(extdata("Niakhar.csv"), "text", sep = ";", dec = ",")
  presence <- df[df$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]

  tab <- sdmApp_background(presence, env,
    n = 300, species = "Faidherbia albida"
  )
  expect_identical(names(tab), c("x", "y", "Faidherbia.albida"))
  expect_equal(sum(tab$Faidherbia.albida == 0), 300)
  bg_cells <- terra::cellFromXY(env, as.matrix(tab[tab[[3]] == 0, 1:2]))
  pr_cells <- terra::cellFromXY(env, as.matrix(presence))
  expect_length(intersect(bg_cells, pr_cells), 0)
  expect_error(sdmApp_background(data.frame(x = 0, y = 0), env), "inside")
})

test_that("WorldClim layer names are harmonised to bio1 ... bio19", {
  skip_if_not(app_deps_available("terra"))
  h <- app_helpers()
  r <- terra::rast(nrows = 2, ncols = 2, nlyrs = 3)
  names(r) <- c("wc2.1_10m_bio_1", "wc2.1_10m_bio_12", "bio03")
  harmonise <- sdmApp:::harmonise_bio_names
  expect_identical(names(harmonise(r)), c("bio1", "bio12", "bio3"))
  names(r) <- c("bio1", "elev", "slope")
  expect_identical(names(harmonise(r)), c("bio1", "elev", "slope"))
})

test_that("GBIF and WorldClim downloads work", {
  skip_on_cran()
  skip_on_ci()
  skip_if_offline("api.gbif.org")
  skip_if_not_installed("rgbif")
  skip_if_not_installed("geodata")
  h <- app_helpers()
  senegal <- c(-17.6, -11.3, 12.2, 16.8)

  occ <- sdmApp_gbif("Faidherbia albida", senegal, limit = 50)
  expect_true(nrow(occ) > 0)
  expect_true(all(occ$lon >= senegal[1] & occ$lon <= senegal[2]))

  wc <- sdmApp_worldclim(senegal, res = 10, path = tempdir())
  expect_identical(names(wc), paste0("bio", 1:19))
})
