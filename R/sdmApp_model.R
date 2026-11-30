# Species distribution models: fitting, ensembles, projection and
# interpretation.

#' Modelling methods available in sdmApp
#'
#' @return A data frame with one row per method: its `id` (to pass to
#'   [sdmApp_fit()]), `label`, `group` and the `package` it needs.
#' @examples
#' sdmApp_methods()
#' @export
sdmApp_methods <- function() {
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
  m <- sdmApp_methods()
  m$label[match(method, m$id)]
}

# Values of the predictors at the occurrence points, with the species column
# renamed to `pa` and a `row` column pointing back to the input rows.
# Points falling outside the rasters (NA values) are dropped.
extract_predictors <- function(env, occ, species) {
  vals <- terra::extract(env, terra::vect(occ), ID = FALSE)
  vals$pa <- occ[[species]]
  vals$row <- seq_len(nrow(vals))
  vals[stats::complete.cases(vals), , drop = FALSE]
}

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

#' Fit and cross-validate a species distribution model
#'
#' The occurrence points are split into folds, randomly or with `fold_ids`
#' (for example the `folds_ids` of a `blockCV::cv_spatial()` object). For
#' each fold a model is fitted on the other folds and evaluated on the
#' left-out points with the AUC, the maximum true skill statistic
#' ([sdmApp_tss()]) and the continuous Boyce index ([sdmApp_boyce()],
#' against `background_size` random cells). The out-of-fold predictions of
#' all folds are pooled to choose the presence/absence threshold (maximum
#' TSS). The model used for the maps is then fitted on all the data. The
#' spread of the fold models' predictions (their standard deviation, cell
#' by cell) maps where the prediction depends on which points were used,
#' that is its uncertainty.
#'
#' Methods (see [sdmApp_methods()]): `"bioclim"`, `"domain"` and `"mahal"`
#' (profile methods of \pkg{dismo}, using the presences only), `"glm"`
#' (logistic regression), `"maxent"` (MaxEnt, needs Java and \pkg{rJava}),
#' `"maxnet"` (MaxEnt without Java, Phillips et al. 2017, with feature
#' classes chosen from the number of presences as in MaxEnt's auto
#' features), `"brt"` (boosted regression trees with \pkg{gbm}, set up as
#' recommended by Elith et al. 2008, the number of trees chosen by internal
#' cross-validation), `"rf"` (random forest) and `"svm"` (support vector
#' machine with \pkg{kernlab}).
#'
#' @param env A `SpatRaster` of the predictors (all its layers are used).
#' @param occ An `sf` object of presence (1) and absence or background (0)
#'   points, for example from [sdmApp_occurrences()].
#' @param species Name of the 0/1 column of `occ`.
#' @param method Modelling method, see Details.
#' @param k Number of random folds (ignored when `fold_ids` is given).
#' @param fold_ids Optional fold number of each row of `occ`.
#' @param seed Seed for the random folds and background sample.
#' @param background_size Number of random cells used by the Boyce index.
#' @param uncertainty Map the standard deviation of the fold models'
#'   predictions (one more prediction per fold).
#'
#' @return An object of class `sdmApp_fit`: a list with the `method`, the
#'   `predictors`, the fitting `data`, the per-fold `models` and
#'   `fold_metrics` (AUC, TSS and Boyce index of each fold), the pooled
#'   out-of-fold predictions `oof` and their `evaluation`, the `threshold`,
#'   the final `model`, the `settings` used, and the maps: `prediction`
#'   (suitability), `presence_absence`, `presence_probability` and, when
#'   asked for, `uncertainty` (standard deviation across fold models).
#'
#' @references
#' Elith, J., Leathwick, J. R. and Hastie, T. (2008). A working guide to
#' boosted regression trees. *Journal of Animal Ecology*, 77, 802--813.
#' \doi{10.1111/j.1365-2656.2008.01390.x}
#'
#' Phillips, S. J., Anderson, R. P., Dudik, M., Schapire, R. E. and Blair,
#' M. E. (2017). Opening the black box: an open-source release of Maxent.
#' *Ecography*, 40, 887--893. \doi{10.1111/ecog.03049}
#'
#' @seealso [sdmApp_ensemble()], [sdmApp_project()], [sdmApp_importance()]
#' @examples
#' \donttest{
#' if (requireNamespace("dismo", quietly = TRUE)) {
#'   env <- sdmApp_read_layers(system.file("extdata",
#'     c("bio1.tif", "bio12.tif"),
#'     package = "sdmApp"
#'   ))
#'   occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'     package = "sdmApp"
#'   ))
#'   occ <- sdmApp_occurrences(occ[1:500, ], "X_WGS84", "Y_WGS84",
#'     "Faidherbia.albida",
#'     crs = terra::crs(env)
#'   )
#'   fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "glm", k = 3)
#'   fit
#'   sdmApp_importance(fit)
#' }
#' }
#' @export
sdmApp_fit <- function(env, occ, species, method = "glm", k = 5,
                       fold_ids = NULL, seed = 1994,
                       background_size = 5000, uncertainty = TRUE) {
  methods <- sdmApp_methods()
  if (!method %in% methods$id) {
    stop("Unknown modelling method '", method, "'. Choose one of: ",
      paste(methods$id, collapse = ", "), ".",
      call. = FALSE
    )
  }
  for (pkg in unique(c("dismo", methods$package[methods$id == method]))) {
    if (!requireNamespace(pkg, quietly = TRUE)) {
      stop(sdm_method_label(method), " needs the '", pkg, "' package: ",
        "install.packages(\"", pkg, "\")",
        call. = FALSE
      )
    }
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
      tss = sdmApp_tss(pres, abs)$tss,
      boyce = sdmApp_boyce(predict_sdm(model, background), pres)$boyce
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
  threshold <- sdmApp_tss(oof_p, oof_a)$threshold

  model <- fit_sdm(method, dat, predictors)
  maps <- sdm_maps(
    terra::predict(env, model, fun = predict_sdm, na.rm = TRUE), threshold
  )
  if (uncertainty && length(models) > 1L) {
    maps$uncertainty <- fold_sd(models, env)
  }

  out <- c(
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
      threshold = threshold,
      settings = list(
        k = if (is.null(fold_ids)) k else length(unique(fold_ids)),
        spatial = !is.null(fold_ids), seed = seed,
        background_size = background_size, n_points = nrow(occ)
      )
    ),
    maps
  )
  class(out) <- "sdmApp_fit"
  out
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
  presence_probability <- sdmApp_TimesRasters(
    prediction, presence_absence
  )
  names(presence_probability) <- "Probability of presence"
  list(
    prediction = prediction,
    presence_absence = presence_absence,
    presence_probability = presence_probability
  )
}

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

#' Ensemble of fitted models
#'
#' Weighted average of models fitted with [sdmApp_fit()] (Araujo and New
#' 2007). Each model's map is rescaled to \[0, 1\] and weighted by its mean
#' cross-validated AUC or TSS, or equally. Models whose mean AUC is below
#' `min_auc` are left out. The ensemble is evaluated on the weighted average
#' of the members' out-of-fold predictions, which are out-of-sample.
#'
#' Two maps show where the members disagree: the weighted standard
#' deviation of their rescaled predictions (`uncertainty`), and the
#' weighted share of members predicting presence with their own threshold
#' (`agreement`, the committee average of Araujo and New 2007): 0 or 1
#' where they all agree, intermediate values where they do not.
#'
#' @param fits A list of `sdmApp_fit` objects fitted on the same grid
#'   (`NULL` elements are dropped).
#' @param weight `"auc"`, `"tss"` or `"equal"`.
#' @param min_auc Models with a lower mean AUC are left out.
#'
#' @return An object of class `sdmApp_ensemble`: a list with the `members`
#'   and their `member_weights`, a `weights` table, out-of-fold `metrics`,
#'   the `threshold`, the `settings` used, the same maps as
#'   [sdmApp_fit()] and the `uncertainty` and `agreement` maps.
#'
#' @references Araujo, M. B. and New, M. (2007). Ensemble forecasting of
#'   species distributions. *Trends in Ecology and Evolution*, 22, 42--47.
#'   \doi{10.1016/j.tree.2006.09.010}
#' @export
sdmApp_ensemble <- function(fits, weight = c("auc", "tss", "equal"),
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
  rescaled <- lapply(members, function(f) rescale_to_map(f$prediction, f))
  prediction <- Reduce(`+`, Map(`*`, rescaled, w_members))
  uncertainty <- weighted_sd(rescaled, w_members)
  names(uncertainty) <- "Uncertainty (SD across models)"
  agreement <- weighted_share(
    lapply(members, `[[`, "presence_absence"), w_members
  )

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
  tss <- sdmApp_tss(oof_p, oof_a)
  evaluation <- evaluate_pa(p = oof_p, a = oof_a)
  background <- sample_cells(prediction, 5000)[[1]]

  out <- c(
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
        row.names = NULL,
        check.names = FALSE
      ),
      metrics = data.frame(
        Metric = c("AUC", "TSS (max)", "Boyce index"),
        Value = c(
          evaluation@auc, tss$tss,
          sdmApp_boyce(background, oof_p)$boyce
        )
      ),
      evaluation = evaluation,
      threshold = tss$threshold,
      settings = list(
        models = vapply(fits, function(f) f$method, ""),
        weight = weight, min_auc = min_auc
      )
    ),
    sdm_maps(prediction, tss$threshold),
    list(uncertainty = uncertainty, agreement = agreement)
  )
  class(out) <- "sdmApp_ensemble"
  out
}

# Weighted standard deviation across maps, cell by cell (weights summing
# to one: the spread of a weighted average).
weighted_sd <- function(layers, weights = rep(1, length(layers))) {
  r <- terra::rast(layers)
  w <- weights / sum(weights)
  m <- sum(r * w)
  sqrt(sum((r - m)^2 * w))
}

# Weighted share of presence/absence maps predicting presence.
weighted_share <- function(layers, weights) {
  out <- sum(terra::rast(layers) * (weights / sum(weights)))
  names(out) <- "Agreement (share of models predicting presence)"
  out
}

# Standard deviation of the predictions of a fit's fold models on `env`.
fold_sd <- function(models, env) {
  preds <- lapply(models, function(m) {
    terra::predict(env, m, fun = predict_sdm, na.rm = TRUE)
  })
  out <- weighted_sd(preds)
  names(out) <- "Uncertainty (SD across folds)"
  out
}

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

#' Project a model to new conditions
#'
#' Predicts a fit ([sdmApp_fit()]) or an ensemble ([sdmApp_ensemble()]) on
#' new layers holding the predictors under the same names, for example a
#' future climate scenario.
#'
#' @param x An `sdmApp_fit` or `sdmApp_ensemble` object.
#' @param newenv A `SpatRaster` of the projection layers.
#' @param uncertainty Map the uncertainty of the projection: the standard
#'   deviation across the fold models of a fit, or across the members of an
#'   ensemble (with their `agreement`, see [sdmApp_ensemble()]). For
#'   projections to future climates the spread between models is often the
#'   largest source of uncertainty.
#'
#' @return An object of class `sdmApp_projection`: a list with the
#'   projected suitability (`prediction`) and `presence_absence` (with the
#'   model's threshold), the `mess` map ([sdmApp_mess()]; for an
#'   ensemble, the minimum over its members) and, when asked for,
#'   `uncertainty` (and `agreement` for an ensemble). When `newenv` shares
#'   the grid of the fitted maps, also the `change` in suitability, the
#'   `range_change` map (absent, lost, gained, stable presence) and a
#'   `range_summary` table.
#' @export
sdmApp_project <- function(x, newenv, uncertainty = TRUE) {
  extra <- list()
  if (identical(x$method, "ensemble")) {
    raw <- lapply(x$members, predict_surface, newenv = newenv)
    rescaled <- Map(rescale_to_map, raw, x$members)
    projected <- Reduce(`+`, Map(`*`, rescaled, x$member_weights))
    if (uncertainty) {
      extra$uncertainty <- weighted_sd(rescaled, x$member_weights)
      names(extra$uncertainty) <- "Uncertainty (SD across models)"
      extra$agreement <- weighted_share(
        Map(function(r, f) r >= f$threshold, raw, x$members),
        x$member_weights
      )
    }
  } else {
    projected <- predict_surface(x, newenv)
    if (uncertainty && length(x$models) > 1L) {
      extra$uncertainty <- fold_sd(x$models, newenv[[x$predictors]])
    }
  }
  future <- sdm_maps(projected, x$threshold)
  names(future$prediction) <- "Projected suitability"
  names(future$presence_absence) <- "Projected presence/absence"

  # MESS of each model on its own predictors and fitting data; for an
  # ensemble, a cell is as novel as it is for its most novel member.
  fits <- if (identical(x$method, "ensemble")) x$members else list(x)
  mess <- lapply(fits, function(f) {
    sdmApp_mess(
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
  out <- c(out, extra)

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
  class(out) <- "sdmApp_projection"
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

#' Permutation importance of the predictors
#'
#' One minus the correlation between a model's predictions on its fitting
#' data and its predictions once a predictor's values are shuffled,
#' averaged over `n_rep` shuffles, as in \pkg{biomod2} (Thuiller et al.
#' 2009). 0 means the model ignores the predictor; values near 1 mean it
#' drives the predictions. It is computed the same way for every method and
#' for ensembles, so models can be compared.
#'
#' @param x An `sdmApp_fit` or `sdmApp_ensemble` object.
#' @param n_rep Number of shuffles per predictor.
#' @param seed Seed of the shuffles.
#'
#' @return A data frame with the `variable`, its `importance` and its
#'   `percent` share of the total.
#'
#' @references Thuiller, W., Lafourcade, B., Engler, R. and Araujo, M. B.
#'   (2009). BIOMOD: a platform for ensemble forecasting of species
#'   distributions. *Ecography*, 32, 369--373.
#'   \doi{10.1111/j.1600-0587.2008.05742.x}
#' @export
sdmApp_importance <- function(x, n_rep = 5, seed = 1994) {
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

#' Response curves
#'
#' Marginal response curves: each numeric predictor varies over its
#' observed range while the others are held at their median (first value
#' for factors).
#'
#' @param x An `sdmApp_fit` or `sdmApp_ensemble` object.
#' @param n Number of points of each curve.
#'
#' @return A data frame with the `variable`, its `value` and the
#'   `prediction`.
#' @export
sdmApp_response <- function(x, n = 100) {
  predictors <- model_predictors(x)
  dat <- model_data(x)[, predictors, drop = FALSE]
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
      prediction = predict_table(x, grid)
    )
  })
  do.call(rbind, curves)
}

#' @export
print.sdmApp_fit <- function(x, ...) {
  cat(
    "sdmApp model:", sdm_method_label(x$method), "for", x$species, "\n"
  )
  cat("Predictors:", paste(x$predictors, collapse = ", "), "\n")
  cat(
    sum(x$data$pa == 1), "presences and", sum(x$data$pa == 0),
    "absences;", x$settings$k,
    if (isTRUE(x$settings$spatial)) "spatial" else "random",
    "cross-validation folds\n\n"
  )
  m <- x$fold_metrics[, c("auc", "tss", "boyce")]
  print(data.frame(
    Metric = c("AUC", "TSS (max)", "Boyce index"),
    Mean = vapply(m, mean, numeric(1), na.rm = TRUE),
    SD = vapply(m, stats::sd, numeric(1), na.rm = TRUE),
    row.names = NULL
  ), digits = 3)
  cat("\nThreshold (maximum TSS):", format(x$threshold, digits = 3), "\n")
  invisible(x)
}

#' @export
print.sdmApp_ensemble <- function(x, ...) {
  cat("sdmApp ensemble for", x$species, "\n\n")
  print(x$weights, digits = 3, row.names = FALSE)
  cat("\nOut-of-fold evaluation:\n")
  print(x$metrics, digits = 3, row.names = FALSE)
  invisible(x)
}

#' @export
print.sdmApp_projection <- function(x, ...) {
  cat("sdmApp projection:", paste(names(x), collapse = ", "), "\n")
  if (!is.null(x$range_summary)) {
    s <- x$range_summary
    s$Value <- format(s$Value, drop0trailing = TRUE)
    print(s, row.names = FALSE)
  }
  mess <- terra::values(x$mess)
  cat(
    "Cells with novel conditions (MESS < 0):",
    paste0(round(100 * mean(mess < 0, na.rm = TRUE), 1), "%\n")
  )
  invisible(x)
}
