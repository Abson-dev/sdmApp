# Pure helper functions used by the sdmApp shiny interface.
#
# Everything here works on terra (SpatRaster) and sf objects and has no
# dependency on shiny, so it can be unit tested from tests/testthat.

# The tidy-evaluation pronoun used inside ggplot2::aes(). Binding it here
# lets static checkers see it; aes() still treats the bare `.data` symbol as
# the pronoun.
.data <- ggplot2::.data

# Modelling methods offered by the interface ---------------------------------

sdm_methods <- function() {
  data.frame(
    id = c(
      "bioclim", "domain", "mahal", "glm", "maxent", "maxnet", "brt", "rf",
      "svm"
    ),
    label = c(
      "Bioclim", "Domain", "Mahalanobis distance",
      "Generalized Linear Models", "MaxEnt (Java)", "MaxEnt (maxnet)",
      "Boosted Regression Trees", "Random Forest", "Support Vector Machines"
    ),
    group = c(
      "Profile models", "Profile models", "Profile models",
      "Classical regression models", rep("Machine learning models", 5)
    ),
    package = c(
      "dismo", "dismo", "dismo", "stats", "rJava", "maxnet", "gbm",
      "randomForest", "kernlab"
    ),
    stringsAsFactors = FALSE
  )
}

sdm_method_label <- function(method) {
  m <- sdm_methods()
  m$label[match(method, m$id)]
}

# Reading data ---------------------------------------------------------------

raster_file_types <- function() {
  c("tif", "tiff", "grd", "asc", "sdat", "rst", "nc", "envi", "bil", "img")
}

occurrence_file_types <- function() {
  c(
    text = "csv", text = "txt", Excel = "xlsx", Excel = "xls",
    SPSS = "sav", SPSS = "zsav", SPSS = "por", Stata = "dta",
    SAS = "sas7bdat"
  )
}

# File type ("text", "Excel", "SPSS", "Stata" or "SAS") from the extension.
occurrence_type <- function(path) {
  ext <- tolower(tools::file_ext(path))
  types <- occurrence_file_types()
  type <- names(types)[match(ext, types)]
  if (is.na(type)) {
    stop("Unsupported occurrence file extension: '.", ext, "'.",
      call. = FALSE
    )
  }
  type
}

# Read raster layers into a single SpatRaster. Layers that do not share the
# geometry of the first one are resampled onto it (nearest neighbour for
# categorical layers, bilinear otherwise). Layer names are the file names
# without extension.
read_env_layers <- function(paths, categorical = character()) {
  if (length(paths) == 0L) {
    stop("No raster file selected.", call. = FALSE)
  }
  layer_names <- tools::file_path_sans_ext(basename(paths))
  layers <- lapply(seq_along(paths), function(i) {
    r <- terra::rast(paths[[i]])[[1]]
    names(r) <- layer_names[[i]]
    r
  })
  ref <- layers[[1]]
  layers <- lapply(layers, function(r) {
    is_cat <- names(r) %in% categorical
    if (!terra::compareGeom(ref, r, stopOnError = FALSE)) {
      method <- if (is_cat) "near" else "bilinear"
      if (!terra::same.crs(ref, r)) {
        r <- terra::project(r, ref, method = method)
      } else {
        r <- terra::resample(r, ref, method = method)
      }
    }
    if (is_cat) {
      r <- terra::as.factor(r)
    }
    r
  })
  terra::rast(layers)
}

# Read an occurrence table in one of the supported formats.
read_occurrences <- function(path, type, sep = ";", dec = ",") {
  out <- switch(type,
    text = utils::read.table(path,
      header = TRUE, sep = sep, dec = dec,
      stringsAsFactors = FALSE, check.names = TRUE
    ),
    Excel = readxl::read_excel(path, .name_repair = "universal_quiet"),
    SPSS = haven::read_sav(path),
    Stata = haven::read_dta(path),
    SAS = haven::read_sas(path),
    stop("Unknown occurrence file type: ", type, call. = FALSE)
  )
  as.data.frame(out)
}

# Turn an occurrence table into an sf point layer holding a single numeric
# presence (1) / absence (0) column named after `species`.
occ_as_sf <- function(df, lon, lat, species, crs) {
  for (col in c(lon, lat, species)) {
    if (!col %in% names(df)) {
      stop("Column '", col, "' not found in the occurrence data.",
        call. = FALSE
      )
    }
  }
  pa <- suppressWarnings(as.numeric(as.character(df[[species]])))
  if (!all(pa[!is.na(pa)] %in% c(0, 1))) {
    stop("The species column '", species, "' must only contain 0 ",
      "(absence) and 1 (presence).",
      call. = FALSE
    )
  }
  out <- data.frame(
    lon = suppressWarnings(as.numeric(as.character(df[[lon]]))),
    lat = suppressWarnings(as.numeric(as.character(df[[lat]]))),
    pa = pa
  )
  out <- out[stats::complete.cases(out), , drop = FALSE]
  names(out)[3] <- species
  sf::st_as_sf(out, coords = c("lon", "lat"), crs = crs)
}

# Spatial thinning of the presences of an occurrence table (absences and
# rows without coordinates are kept), with sdmApp::sdmApp_thin(). Returns
# the kept rows; the attribute "thinned" gives the number removed.
thin_occurrences <- function(df, lon, lat, species, crs, distance) {
  pts <- occ_as_sf(df, lon, lat, species, crs)
  pts$.row <- as.integer(rownames(pts))
  kept <- sdmApp::sdmApp_thin(pts, distance, column = species)
  drop <- setdiff(pts$.row, kept$.row)
  out <- if (length(drop)) df[-drop, , drop = FALSE] else df
  attr(out, "thinned") <- length(drop)
  out
}

# Summaries ------------------------------------------------------------------

env_summary <- function(env) {
  mm <- terra::minmax(env, compute = TRUE)
  data.frame(
    Layer = names(env),
    Minimum = as.numeric(mm[1, ]),
    Maximum = as.numeric(mm[2, ]),
    check.names = FALSE
  )
}

env_description <- function(env) {
  e <- as.vector(terra::ext(env))
  sprintf(
    "%d layer(s). Extent: xmin = %s, xmax = %s, ymin = %s, ymax = %s.",
    terra::nlyr(env), signif(e[["xmin"]], 6), signif(e[["xmax"]], 6),
    signif(e[["ymin"]], 6), signif(e[["ymax"]], 6)
  )
}

occ_summary <- function(df) {
  data.frame(
    Variable = names(df),
    Type = vapply(df, function(x) class(x)[1], character(1)),
    Levels = vapply(df, function(x) length(unique(x)), integer(1)),
    Missing = vapply(df, function(x) sum(is.na(x)), integer(1)),
    Minimum = vapply(df, function(x) {
      if (is.numeric(x)) min(x, na.rm = TRUE) else NA_real_
    }, numeric(1)),
    Maximum = vapply(df, function(x) {
      if (is.numeric(x)) max(x, na.rm = TRUE) else NA_real_
    }, numeric(1)),
    row.names = NULL,
    check.names = FALSE
  )
}

# Spatial analysis -----------------------------------------------------------

# Values of the predictors at the occurrence points, with the species column
# renamed to `pa` and a `row` column pointing back to the input rows.
# Points falling outside the rasters (NA values) are dropped.
extract_predictors <- function(env, occ, species) {
  vals <- terra::extract(env, terra::vect(occ), ID = FALSE)
  vals$pa <- occ[[species]]
  vals$row <- seq_len(nrow(vals))
  vals[stats::complete.cases(vals), , drop = FALSE]
}

# Pearson correlation between layers, computed over all raster cells.
correlation_matrix <- function(env) {
  terra::layerCor(env, "cor", use = "complete.obs")$correlation
}

correlation_pvalues <- function(env, occ, species) {
  vals <- extract_predictors(env, occ, species)
  ggcorrplot::cor_pmat(vals[names(env)])
}

fold_summary <- function(cv) {
  rec <- cv$records
  n_test <- rowSums(rec[, grepl("^test", names(rec)), drop = FALSE])
  n_train <- rowSums(rec[, grepl("^train", names(rec)), drop = FALSE])
  data.frame(
    fold = seq_len(nrow(rec)), rec,
    test_percent = round(100 * n_test / (n_test + n_train), 1),
    check.names = FALSE
  )
}

# Model fitting --------------------------------------------------------------

# Fit one model on a training table holding the predictors and a 0/1 `pa`
# column. Profile methods only use the presences.
fit_sdm <- function(method, train, predictors) {
  x <- train[, predictors, drop = FALSE]
  presences <- x[train$pa == 1, , drop = FALSE]
  switch(method,
    bioclim = dismo::bioclim(presences),
    domain = dismo::domain(presences),
    mahal = dismo::mahal(presences),
    maxent = dismo::maxent(x = x, p = train$pa),
    maxnet = maxnet::maxnet(
      p = train$pa, data = x,
      f = maxnet::maxnet.formula(train$pa, x, classes = maxnet_classes(train))
    ),
    brt = fit_brt(x, train$pa),
    glm = stats::glm(pa ~ .,
      data = cbind(x, pa = train$pa),
      family = stats::binomial()
    ),
    rf = withCallingHandlers(
      randomForest::randomForest(x = x, y = train$pa),
      warning = function(w) {
        # 0/1 response fitted as a regression on purpose, to get a
        # probability-like output.
        if (grepl("regression", conditionMessage(w))) {
          invokeRestart("muffleWarning")
        }
      }
    ),
    svm = kernlab::ksvm(pa ~ ., data = cbind(x, pa = train$pa)),
    stop("Unknown modelling method: ", method, call. = FALSE)
  )
}

# Predicted suitability for a table of predictor values, as a numeric
# vector. Used both for evaluation and (through terra::predict) for maps.
predict_sdm <- function(model, newdata, ...) {
  if (inherits(model, "glm")) {
    out <- stats::predict(model, newdata, type = "response")
  } else if (inherits(model, "ksvm")) {
    out <- kernlab::predict(model, newdata)
  } else if (inherits(model, "randomForest")) {
    out <- stats::predict(model, newdata)
  } else if (inherits(model, "maxnet")) {
    out <- stats::predict(model, newdata, type = "cloglog")
  } else if (inherits(model, "gbm")) {
    out <- gbm::predict.gbm(model, newdata,
      n.trees = model$best_trees, type = "response"
    )
  } else {
    out <- dismo::predict(model, newdata)
  }
  as.numeric(out)
}

# Feature classes of maxnet, chosen from the number of presences as in
# MaxEnt's "auto features" (Phillips and Dudik 2008): linear below 10
# presences, plus quadratic from 10, plus hinge from 15.
maxnet_classes <- function(train) {
  n <- sum(train$pa == 1)
  if (n < 10) "l" else if (n < 15) "lq" else "lqh"
}

# Boosted regression trees as recommended by Elith et al. (2008): Bernoulli
# deviance, tree complexity 3, bag fraction 0.75 and a learning rate of
# 0.01, the number of trees being chosen by an internal 5-fold
# cross-validation. Small data sets get a slower learning rate so that
# enough trees are fitted.
fit_brt <- function(x, pa, n_trees = 2000) {
  dat <- cbind(x, pa = pa)
  shrinkage <- if (nrow(dat) < 250) 0.005 else 0.01
  # gbm prints the cross-validation progress with cat().
  model <- NULL
  utils::capture.output(
    model <- suppressMessages(gbm::gbm(pa ~ .,
      data = dat, distribution = "bernoulli", n.trees = n_trees,
      interaction.depth = 3, shrinkage = shrinkage, bag.fraction = 0.75,
      cv.folds = 5, n.cores = 1, verbose = FALSE
    ))
  )
  model$best_trees <- suppressWarnings(
    gbm::gbm.perf(model, method = "cv", plot.it = FALSE)
  )
  model
}

# k-fold cross-validated species distribution model.
#
# The data are split into folds (randomly, or with `fold_ids`, for example
# the `folds_ids` of a blockCV::cv_spatial() object). For each fold a model
# is fitted on the training points and evaluated on the test points with
# the AUC, the maximum TSS and the continuous Boyce index (the latter
# against a sample of `background_size` raster cells). The out-of-fold
# predictions of all folds are pooled to draw the evaluation plots and to
# choose the presence/absence threshold (maximum TSS). The model used for
# the maps is finally fitted on all the data.
fit_sdm_kfold <- function(method, env, occ, species, k = 5,
                          fold_ids = NULL, seed = 1994,
                          background_size = 5000) {
  pkg <- sdm_methods()$package[sdm_methods()$id == method]
  if (length(pkg) == 1L && !requireNamespace(pkg, quietly = TRUE)) {
    stop(sdm_method_label(method), " needs the '", pkg, "' package: ",
      "install.packages(\"", pkg, "\")",
      call. = FALSE
    )
  }
  predictors <- names(env)
  dat <- extract_predictors(env, occ, species)
  if (sum(dat$pa == 1) < 2 || sum(dat$pa == 0) < 1) {
    stop("At least two presences and one absence falling inside the ",
      "rasters are needed.",
      call. = FALSE
    )
  }

  if (is.null(fold_ids)) {
    set.seed(seed)
    folds <- dismo::kfold(nrow(dat), k = k)
  } else {
    if (length(fold_ids) != nrow(occ)) {
      stop("'fold_ids' must have one entry per occurrence point. Re-run ",
        "the spatial blocking with the current occurrence data.",
        call. = FALSE
      )
    }
    folds <- fold_ids[dat$row]
  }

  background <- sample_cells(env, background_size, seed)

  oof <- rep(NA_real_, nrow(dat))
  models <- list()
  metrics <- list()
  for (fold in sort(unique(folds))) {
    is_test <- folds == fold
    train <- dat[!is_test, , drop = FALSE]
    test <- dat[is_test, , drop = FALSE]
    if (!any(test$pa == 1) || !any(test$pa == 0) || !any(train$pa == 1)) {
      next
    }
    model <- fit_sdm(method, train, predictors)
    pred <- predict_sdm(model, test[, predictors, drop = FALSE])
    oof[is_test] <- pred
    models[[length(models) + 1]] <- model
    pres <- pred[test$pa == 1]
    abs <- pred[test$pa == 0]
    metrics[[length(metrics) + 1]] <- data.frame(
      fold = fold,
      n_presence = length(pres),
      n_absence = length(abs),
      auc = evaluate_pa(p = pres, a = abs)@auc,
      tss = sdmApp::sdmApp_tss(pres, abs)$tss,
      boyce = sdmApp::sdmApp_boyce(predict_sdm(model, background), pres)$boyce
    )
  }
  if (length(models) == 0L) {
    stop("No fold contains both presences and absences in its test set. ",
      "Use fewer folds.",
      call. = FALSE
    )
  }
  fold_metrics <- do.call(rbind, metrics)

  evaluated <- !is.na(oof)
  oof_p <- oof[evaluated & dat$pa == 1]
  oof_a <- oof[evaluated & dat$pa == 0]
  evaluation <- evaluate_pa(p = oof_p, a = oof_a)
  threshold <- sdmApp::sdmApp_tss(oof_p, oof_a)$threshold

  model <- fit_sdm(method, dat, predictors)
  maps <- sdm_maps(
    terra::predict(env, model, fun = predict_sdm, na.rm = TRUE), threshold
  )

  c(
    list(
      method = method,
      species = species,
      predictors = predictors,
      data = dat,
      models = models,
      fold_metrics = fold_metrics,
      auc = fold_metrics$auc,
      oof = data.frame(row = dat$row, pa = dat$pa, prediction = oof),
      model = model,
      evaluation = evaluation,
      threshold = threshold
    ),
    maps
  )
}

# dismo::evaluate() quietly: a model predicting the same value everywhere
# (for example a lasso-penalised maxnet with very few presences) makes its
# correlation warn, while its AUC of 0.5 already tells the story.
evaluate_pa <- function(p, a) {
  withCallingHandlers(dismo::evaluate(p = p, a = a), warning = function(w) {
    if (grepl("standard deviation is zero", conditionMessage(w))) {
      invokeRestart("muffleWarning")
    }
  })
}

# Random sample of up to `size` cells with values in every layer, as a data
# frame. Sampling without terra's na.rm and dropping incomplete rows avoids
# warnings when there are fewer valid cells than requested.
sample_cells <- function(r, size, seed = 1994, ...) {
  set.seed(seed)
  s <- terra::spatSample(r,
    size = min(size, terra::ncell(r)), method = "random",
    as.df = TRUE, na.rm = FALSE, ...
  )
  s[stats::complete.cases(s), , drop = FALSE]
}

# Suitability, presence/absence and masked suitability maps.
sdm_maps <- function(prediction, threshold) {
  names(prediction) <- "Occurrence probability"
  presence_absence <- prediction >= threshold
  names(presence_absence) <- "Presence/absence"
  presence_probability <- sdmApp::sdmApp_TimesRasters(
    prediction, presence_absence
  )
  names(presence_probability) <- "Probability of presence"
  list(
    prediction = prediction,
    presence_absence = presence_absence,
    presence_probability = presence_probability
  )
}

# Mean and standard deviation of the cross-validation metrics, as a table.
metrics_summary <- function(fold_metrics) {
  m <- fold_metrics[, c("auc", "tss", "boyce")]
  data.frame(
    Metric = c("AUC", "TSS (max)", "Boyce index"),
    Mean = vapply(m, mean, numeric(1), na.rm = TRUE),
    SD = vapply(m, stats::sd, numeric(1), na.rm = TRUE),
    row.names = NULL
  )
}

# Ensembles -------------------------------------------------------------------

# Rescale values to [0, 1] with the range of a model's map, so that models
# on different scales (for example Mahalanobis distances and probabilities)
# can be averaged. Works on numeric vectors and SpatRasters.
rescale_to_map <- function(x, fit) {
  rng <- as.numeric(terra::minmax(fit$prediction))
  if (diff(rng) == 0) {
    return(x * 0 + 0.5)
  }
  (x - rng[1]) / diff(rng)
}

# Weighted average of fitted models (Araujo and New 2007). Each model's map
# is rescaled to [0, 1] and weighted by its mean cross-validated AUC or TSS
# (or equally); models whose mean AUC is below `min_auc` are left out. The
# ensemble is evaluated on the weighted average of the members' out-of-fold
# predictions, which are themselves out-of-sample.
ensemble_sdm <- function(fits, weight = c("auc", "tss", "equal"),
                         min_auc = 0.5) {
  weight <- match.arg(weight)
  fits <- Filter(Negate(is.null), fits)
  if (length(fits) < 2) {
    stop("Fit at least two models before building an ensemble.",
      call. = FALSE
    )
  }
  mean_auc <- vapply(fits, function(f) mean(f$fold_metrics$auc), numeric(1))
  mean_tss <- vapply(fits, function(f) mean(f$fold_metrics$tss), numeric(1))
  used <- mean_auc >= min_auc
  if (sum(used) < 2) {
    stop("An ensemble needs at least two fitted models with a mean AUC of ",
      "at least ", min_auc, ".",
      call. = FALSE
    )
  }
  raw <- switch(weight,
    auc = mean_auc,
    tss = pmax(mean_tss, 0),
    equal = rep(1, length(fits))
  )
  raw[!used] <- 0
  if (sum(raw) == 0) {
    raw[used] <- 1
  }
  w <- raw / sum(raw)
  members <- fits[w > 0]
  w_members <- w[w > 0]

  same_grid <- vapply(members, function(f) {
    terra::compareGeom(f$prediction, members[[1]]$prediction,
      stopOnError = FALSE
    )
  }, logical(1))
  if (!all(same_grid)) {
    stop("All models must be fitted on the same grid.", call. = FALSE)
  }
  prediction <- Reduce(`+`, Map(function(f, wi) {
    rescale_to_map(f$prediction, f) * wi
  }, members, w_members))

  # Out-of-fold ensemble predictions, on the points evaluated by every
  # member.
  parts <- Map(function(f, i) {
    d <- f$oof[!is.na(f$oof$prediction), ]
    d$prediction <- rescale_to_map(d$prediction, f) * w_members[[i]]
    names(d)[3] <- paste0("p", i)
    d
  }, members, seq_along(members))
  oof <- Reduce(function(a, b) merge(a, b, by = c("row", "pa")), parts)
  oof$prediction <- rowSums(oof[, grep("^p[0-9]+$", names(oof)), drop = FALSE])
  oof_p <- oof$prediction[oof$pa == 1]
  oof_a <- oof$prediction[oof$pa == 0]
  tss <- sdmApp::sdmApp_tss(oof_p, oof_a)
  evaluation <- evaluate_pa(p = oof_p, a = oof_a)
  background <- sample_cells(prediction, 5000)[[1]]

  c(
    list(
      method = "ensemble",
      species = members[[1]]$species,
      members = members,
      member_weights = w_members,
      weights = data.frame(
        Model = vapply(fits, function(f) sdm_method_label(f$method), ""),
        `Mean AUC` = mean_auc,
        `Mean TSS` = mean_tss,
        Weight = w,
        check.names = FALSE
      ),
      metrics = data.frame(
        Metric = c("AUC", "TSS (max)", "Boyce index"),
        Value = c(
          evaluation@auc, tss$tss,
          sdmApp::sdmApp_boyce(background, oof_p)$boyce
        )
      ),
      evaluation = evaluation,
      threshold = tss$threshold
    ),
    sdm_maps(prediction, tss$threshold)
  )
}

# Projection ------------------------------------------------------------------

# Suitability predicted by a fit (or an ensemble) on new environmental
# layers, which must contain the predictors under the same names. Ensembles
# are rescaled with the ranges of the current maps, so values outside
# [0, 1] signal suitability beyond the current extremes.
predict_surface <- function(x, newenv) {
  if (identical(x$method, "ensemble")) {
    parts <- Map(function(f, w) {
      rescale_to_map(predict_surface(f, newenv), f) * w
    }, x$members, x$member_weights)
    return(Reduce(`+`, parts))
  }
  missing <- setdiff(x$predictors, names(newenv))
  if (length(missing) > 0) {
    stop("The projection layers lack predictor(s): ",
      paste(missing, collapse = ", "), ". Layers must have the same names ",
      "as the ones used to fit the model.",
      call. = FALSE
    )
  }
  terra::predict(newenv[[x$predictors]], x$model,
    fun = predict_sdm, na.rm = TRUE
  )
}

# Project a fit or an ensemble to new conditions (for example a future
# climate scenario). Returns the projected suitability and presence/absence,
# the MESS (novel conditions) and, when the new layers share the grid of the
# current ones, the change in suitability and the range change.
project_sdm <- function(x, newenv) {
  future <- sdm_maps(predict_surface(x, newenv), x$threshold)
  names(future$prediction) <- "Projected suitability"
  names(future$presence_absence) <- "Projected presence/absence"

  # MESS of each model on its own predictors and fitting data; for an
  # ensemble, a cell is as novel as it is for its most novel member.
  fits <- if (identical(x$method, "ensemble")) x$members else list(x)
  mess <- lapply(fits, function(f) {
    sdmApp::sdmApp_mess(
      newenv[[f$predictors]], f$data[, f$predictors, drop = FALSE]
    )
  })
  mess <- if (length(mess) == 1L) mess[[1]] else min(terra::rast(mess))
  names(mess) <- "mess"
  out <- list(
    prediction = future$prediction,
    presence_absence = future$presence_absence,
    mess = mess
  )

  if (terra::compareGeom(x$prediction, newenv, stopOnError = FALSE)) {
    out$change <- future$prediction - x$prediction
    names(out$change) <- "Change in suitability"
    # 0 absent in both, 1 lost, 2 gained, 3 present in both.
    range_change <- x$presence_absence + 2 * future$presence_absence
    levels(range_change) <- data.frame(
      id = 0:3,
      change = c("Absent", "Lost", "Gained", "Stable presence")
    )
    names(range_change) <- "Range change"
    out$range_change <- range_change
    out$range_summary <- range_summary(
      x$presence_absence, future$presence_absence
    )
  }
  out
}

# Cells lost, gained and kept between two presence/absence maps.
range_summary <- function(current, projected) {
  cur <- as.logical(terra::values(current))
  fut <- as.logical(terra::values(projected))
  ok <- !is.na(cur) & !is.na(fut)
  cur <- cur[ok]
  fut <- fut[ok]
  n_current <- sum(cur)
  lost <- sum(cur & !fut)
  gained <- sum(!cur & fut)
  data.frame(
    Measure = c(
      "Current range (cells)", "Projected range (cells)", "Lost (cells)",
      "Gained (cells)", "Stable (cells)", "Range change (%)"
    ),
    Value = c(
      n_current, sum(fut), lost, gained, sum(cur & fut),
      if (n_current > 0) round(100 * (gained - lost) / n_current, 1) else NA
    )
  )
}

raster_df <- function(r, name) {
  df <- terra::as.data.frame(r, xy = TRUE, na.rm = TRUE)
  names(df) <- c("x", "y", name)
  df
}

plot_range_change <- function(range_change) {
  ggplot2::ggplot(raster_df(range_change, "change")) +
    ggplot2::geom_raster(ggplot2::aes(
      x = .data[["x"]], y = .data[["y"]], fill = .data[["change"]]
    )) +
    ggplot2::scale_fill_manual(
      values = c(
        Absent = "grey90", Lost = "#d7301f", Gained = "#2b8cbe",
        "Stable presence" = "#31a354"
      ),
      drop = FALSE, name = NULL
    ) +
    ggplot2::labs(x = "Longitude", y = "Latitude", title = "Range change") +
    ggplot2::theme_bw()
}

plot_diverging <- function(r, title, name, low = "#d7301f",
                           high = "#2b8cbe") {
  ggplot2::ggplot(raster_df(r, "value")) +
    ggplot2::geom_raster(ggplot2::aes(
      x = .data[["x"]], y = .data[["y"]], fill = .data[["value"]]
    )) +
    ggplot2::scale_fill_gradient2(
      low = low, mid = "white", high = high, midpoint = 0, name = name
    ) +
    ggplot2::labs(x = "Longitude", y = "Latitude", title = title) +
    ggplot2::theme_bw()
}

plot_mess <- function(mess) {
  plot_diverging(mess,
    "Environmental similarity (negative: novel conditions)", "MESS",
    low = "#b2182b", high = "#2166ac"
  )
}

plot_change <- function(change) {
  plot_diverging(change, "Change in suitability", "Change")
}

# Projection outputs that can be shown or downloaded, by available element.
projection_choices <- function(projection) {
  choices <- c(
    "Projected suitability" = "prediction",
    "Projected presence/absence" = "presence_absence",
    "Change in suitability" = "change",
    "Range change" = "range_change",
    "Novel conditions (MESS)" = "mess"
  )
  choices[choices %in% names(projection)]
}

plot_projection <- function(projection, which) {
  switch(which,
    prediction = sdmApp::sdmApp_RasterPlot(projection$prediction),
    presence_absence = sdmApp::sdmApp_PA(projection$presence_absence),
    change = plot_change(projection$change),
    range_change = plot_range_change(projection$range_change),
    mess = plot_mess(projection$mess)
  )
}

# Data access -----------------------------------------------------------------

# Bounding box c(xmin, xmax, ymin, ymax) of a raster, in longitude/latitude.
lonlat_extent <- function(env) {
  poly <- terra::as.polygons(terra::ext(env), crs = terra::crs(env))
  as.vector(terra::ext(terra::project(poly, "EPSG:4326")))
}

# Occurrences of a species from GBIF within a longitude/latitude bounding
# box c(xmin, xmax, ymin, ymax), as unique lon/lat coordinates.
gbif_occurrences <- function(species, extent, limit = 2000) {
  if (!requireNamespace("rgbif", quietly = TRUE)) {
    stop("Install the 'rgbif' package to download GBIF occurrences.",
      call. = FALSE
    )
  }
  res <- rgbif::occ_data(
    scientificName = species,
    hasCoordinate = TRUE,
    hasGeospatialIssue = FALSE,
    decimalLongitude = sprintf("%f,%f", extent[[1]], extent[[2]]),
    decimalLatitude = sprintf("%f,%f", extent[[3]], extent[[4]]),
    limit = limit
  )
  d <- res$data
  if (is.null(d) || nrow(d) == 0L) {
    stop("GBIF returned no georeferenced occurrence for '", species,
      "' in this area.",
      call. = FALSE
    )
  }
  xy <- data.frame(
    lon = as.numeric(d$decimalLongitude),
    lat = as.numeric(d$decimalLatitude)
  )
  xy <- xy[stats::complete.cases(xy) & !(xy$lon == 0 & xy$lat == 0), ]
  unique(xy)
}

# Presence points plus random background (pseudo-absence) points drawn from
# the cells of `env` that hold no presence. Returns a table with x, y and a
# 0/1 column named after the species, in the CRS of `env`.
add_background <- function(presence, env, n = 1000, species = "species",
                           seed = 1) {
  presence <- as.matrix(presence[, 1:2])
  cells <- terra::cellFromXY(env, presence)
  inside <- !is.na(cells)
  if (!any(inside)) {
    stop("No presence point falls inside the environmental layers.",
      call. = FALSE
    )
  }
  presence_cells <- unique(cells[inside])
  candidates <- sample_cells(env[[1]], 2 * n + length(presence_cells), seed,
    cells = TRUE, xy = TRUE
  )
  candidates <- candidates[!candidates$cell %in% presence_cells, ]
  candidates <- utils::head(candidates, n)
  out <- data.frame(
    x = c(presence[inside, 1], candidates$x),
    y = c(presence[inside, 2], candidates$y),
    pa = c(rep(1, sum(inside)), rep(0, nrow(candidates)))
  )
  names(out)[3] <- make.names(species)
  out
}

# Folder where downloaded WorldClim layers are kept between sessions.
worldclim_cache <- function() {
  path <- tools::R_user_dir("sdmApp", "cache")
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
  path
}

# Rename WorldClim / CMIP6 bioclimatic layers to bio1 ... bio19, so that
# current and future layers have the same names.
harmonise_bio_names <- function(r) {
  num <- suppressWarnings(
    as.integer(sub(".*bio_?0*([0-9]+)$", "\\1", names(r)))
  )
  if (all(!is.na(num))) {
    names(r) <- paste0("bio", num)
  }
  r
}

# Current bioclimatic variables from WorldClim 2.1, cropped to a
# longitude/latitude bounding box c(xmin, xmax, ymin, ymax).
worldclim_current <- function(extent, res = 10, path = worldclim_cache()) {
  if (!requireNamespace("geodata", quietly = TRUE)) {
    stop("Install the 'geodata' package to download WorldClim data.",
      call. = FALSE
    )
  }
  r <- geodata::worldclim_global(var = "bio", res = res, path = path)
  harmonise_bio_names(terra::crop(r, terra::ext(extent)))
}

# Future bioclimatic variables from CMIP6 (WorldClim 2.1 downscaling),
# cropped to a longitude/latitude bounding box.
worldclim_future <- function(extent, model, ssp, time, res = 10,
                             path = worldclim_cache()) {
  if (!requireNamespace("geodata", quietly = TRUE)) {
    stop("Install the 'geodata' package to download WorldClim data.",
      call. = FALSE
    )
  }
  r <- geodata::cmip6_world(
    model = model, ssp = ssp, time = time, var = "bioc", res = res,
    path = path
  )
  harmonise_bio_names(terra::crop(r, terra::ext(extent)))
}

# Interpreting a fitted model ------------------------------------------------

# Marginal response curves: each numeric predictor varies over its observed
# range while the others are held at their median.
response_curves <- function(fit, n = 100) {
  predictors <- model_predictors(fit)
  dat <- model_data(fit)[, predictors, drop = FALSE]
  numeric_vars <- predictors[vapply(dat, is.numeric, logical(1))]
  base <- lapply(dat, function(x) {
    if (is.numeric(x)) stats::median(x) else x[[1]]
  })
  curves <- lapply(numeric_vars, function(v) {
    grid <- as.data.frame(base)[rep(1, n), , drop = FALSE]
    grid[[v]] <- seq(min(dat[[v]]), max(dat[[v]]), length.out = n)
    data.frame(
      variable = v,
      value = grid[[v]],
      prediction = predict_table(fit, grid)
    )
  })
  do.call(rbind, curves)
}

plot_response_curves <- function(fit) {
  curves <- response_curves(fit)
  ggplot2::ggplot(
    curves,
    ggplot2::aes(
      x = .data[["value"]], y = .data[["prediction"]]
    )
  ) +
    ggplot2::geom_line(colour = "darkgreen", linewidth = 0.8) +
    ggplot2::facet_wrap(~variable, scales = "free_x") +
    ggplot2::labs(x = NULL, y = "Predicted suitability", title = fit$species) +
    ggplot2::theme_bw()
}

# Predicted suitability of a fit (or an ensemble) for a table of predictor
# values. Ensemble members are rescaled as in ensemble_sdm().
predict_table <- function(x, newdata) {
  if (identical(x$method, "ensemble")) {
    parts <- Map(function(f, w) {
      rescale_to_map(predict_table(f, newdata), f) * w
    }, x$members, x$member_weights)
    return(Reduce(`+`, parts))
  }
  predict_sdm(x$model, newdata[, x$predictors, drop = FALSE])
}

# The data a fit (or an ensemble) was fitted on: for an ensemble, the
# points shared by every member, with the union of their predictors.
model_data <- function(x) {
  if (identical(x$method, "ensemble")) {
    return(Reduce(merge, lapply(x$members, model_data)))
  }
  x$data
}

model_predictors <- function(x) {
  if (identical(x$method, "ensemble")) {
    return(unique(unlist(lapply(x$members, model_predictors))))
  }
  x$predictors
}

# Permutation importance of each predictor, as in biomod2 (Thuiller et al.
# 2009): one minus the correlation between the predictions on the fitting
# data and the predictions once the predictor's values are shuffled,
# averaged over `n_rep` shuffles. 0 means the model ignores the predictor;
# values near 1 mean it drives the predictions. Unlike the importance
# measures built into some algorithms, it works the same way for every
# model and for ensembles, so models can be compared.
variable_importance <- function(x, n_rep = 5, seed = 1994) {
  dat <- model_data(x)
  predictors <- model_predictors(x)
  base <- predict_table(x, dat)
  set.seed(seed)
  imp <- vapply(predictors, function(v) {
    mean(vapply(seq_len(n_rep), function(i) {
      shuffled <- dat
      shuffled[[v]] <- sample(shuffled[[v]])
      r <- suppressWarnings(stats::cor(base, predict_table(x, shuffled)))
      if (is.na(r)) 0 else 1 - r
    }, numeric(1)))
  }, numeric(1))
  data.frame(
    variable = predictors,
    importance = round(unname(imp), 4),
    percent = round(100 * unname(imp) / max(sum(imp), .Machine$double.eps), 1)
  )
}

plot_variable_importance <- function(fit, imp = variable_importance(fit)) {
  imp$variable <- stats::reorder(imp$variable, imp$importance)
  ggplot2::ggplot(
    imp,
    ggplot2::aes(
      x = .data[["importance"]], y = .data[["variable"]]
    )
  ) +
    ggplot2::geom_col(fill = "steelblue") +
    ggplot2::labs(
      x = "Permutation importance (1 - correlation)", y = NULL,
      title = fit$species
    ) +
    ggplot2::theme_bw()
}

evaluation_types <- function() {
  c("ROC", "density", "boxplot", "kappa", "FPR", "prevalence")
}

# Draw an evaluation plot (base graphics) for the best model of a fit.
plot_evaluation <- function(fit, type) {
  ev <- fit$evaluation
  switch(type,
    density = raster::density(ev),
    boxplot = raster::boxplot(ev,
      col = c("red", "green"),
      xlab = fit$species
    ),
    raster::plot(ev, type)
  )
  invisible(NULL)
}

# Map of a fitted model: "probability", "presence_absence" or
# "presence_probability".
plot_sdm_map <- function(fit, which = "probability") {
  switch(which,
    probability = sdmApp::sdmApp_RasterPlot(fit$prediction),
    presence_absence = sdmApp::sdmApp_PA(fit$presence_absence),
    presence_probability = sdmApp::sdmApp_RasterPlot(fit$presence_probability),
    stop("Unknown map type: ", which, call. = FALSE)
  )
}

sdm_map_raster <- function(fit, which = "probability") {
  switch(which,
    probability = fit$prediction,
    presence_absence = fit$presence_absence,
    presence_probability = fit$presence_probability
  )
}

# Plot customisation (Data Upload tab) ---------------------------------------

# Apply the options chosen in the "Change aesthetics" panel to a ggplot.
# `opts` is a list with the same names as the corresponding shiny inputs.
style_plot <- function(p, opts) {
  theme_fun <- switch(opts$theme %||% "bw",
    bw = ggplot2::theme_bw,
    classic = ggplot2::theme_classic,
    dark = ggplot2::theme_dark,
    grey = ggplot2::theme_grey,
    light = ggplot2::theme_light,
    linedraw = ggplot2::theme_linedraw,
    minimal = ggplot2::theme_minimal,
    ggplot2::theme_bw
  )
  p <- p + theme_fun()

  if (isTRUE(opts$label_axes)) {
    p <- p + ggplot2::labs(x = opts$lab_x, y = opts$lab_y)
  }
  if (isTRUE(opts$add_title)) {
    p <- p + ggplot2::ggtitle(opts$title)
  }
  if (identical(opts$adj_leg, "Change legend")) {
    p <- p + ggplot2::labs(fill = opts$leg_ttl)
  }

  th <- list(plot.title = ggplot2::element_text(hjust = 0.5, size = 10))
  if (isTRUE(opts$adj_fnt_sz)) {
    th$axis.title <- ggplot2::element_text(size = opts$fnt_sz_ttl)
    th$axis.text <- ggplot2::element_text(size = opts$fnt_sz_ax)
  }
  if (isTRUE(opts$adj_fnt)) {
    th$text <- ggplot2::element_text(family = opts$font)
  }
  if (isTRUE(opts$rot_txt)) {
    th$axis.text.x <- ggplot2::element_text(angle = 45, hjust = 1)
  }
  if (identical(opts$adj_leg, "Remove legend")) {
    th$legend.position <- "none"
  }
  if (identical(opts$adj_leg, "Change legend")) {
    th$legend.position <- opts$pos_leg
  }
  if (isTRUE(opts$adj_grd) && isTRUE(opts$grd_maj)) {
    th$panel.grid.major <- ggplot2::element_blank()
  }
  if (isTRUE(opts$adj_grd) && isTRUE(opts$grd_min)) {
    th$panel.grid.minor <- ggplot2::element_blank()
  }
  p + do.call(ggplot2::theme, th)
}

# Small utilities -------------------------------------------------------------

`%||%` <- function(x, y) if (is.null(x)) y else x

# Save a plot to `file` as png or pdf. `draw` is either a ggplot object or a
# function drawing with base graphics.
save_plot <- function(file, draw, type = "png") {
  if (identical(type, "pdf")) {
    grDevices::pdf(file)
  } else {
    grDevices::png(file, width = 800, height = 600)
  }
  on.exit(grDevices::dev.off(), add = TRUE)
  if (is.function(draw)) {
    draw()
  } else {
    print(draw)
  }
  invisible(file)
}

# Map of one environmental layer: discrete colours for categorical layers,
# a continuous ramp otherwise.
plot_env_layer <- function(layer) {
  if (!terra::is.factor(layer)) {
    return(sdmApp::sdmApp_RasterPlot(layer))
  }
  df <- terra::as.data.frame(layer, xy = TRUE, na.rm = TRUE)
  names(df) <- c("x", "y", "value")
  df$value <- factor(df$value)
  ggplot2::ggplot(df) +
    ggplot2::geom_raster(ggplot2::aes(
      x = .data[["x"]], y = .data[["y"]],
      fill = .data[["value"]]
    )) +
    ggplot2::labs(x = "Longitude", y = "Latitude", fill = NULL) +
    ggplot2::ggtitle(names(layer)) +
    ggplot2::theme_bw()
}
