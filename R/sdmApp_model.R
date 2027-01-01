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

# Check the predictors and the occurrences given to sdmApp_fit() and
# sdmApp_tune(), and return them as a SpatRaster and an sf object with a
# numeric 0/1 species column, in the coordinate reference system of `env`.
check_model_input <- function(env, occ, species) {
  if (inherits(env, "Raster")) {
    env <- terra::rast(env)
  }
  if (!inherits(env, "SpatRaster")) {
    stop("'env' must be a SpatRaster of the predictors.", call. = FALSE)
  }
  valid <- make.names(names(env), unique = TRUE)
  if (!identical(names(env), valid)) {
    bad <- names(env)[names(env) != valid]
    stop("The layers of 'env' need unique names that are valid in R. ",
      "Rename: ", paste0("'", bad, "'", collapse = ", "), ", for example ",
      "with names(env) <- make.names(names(env), unique = TRUE).",
      call. = FALSE
    )
  }
  reserved <- intersect(names(env), c("pa", "row"))
  if (length(reserved)) {
    stop("Rename the layer(s) ", paste0("'", reserved, "'", collapse = ", "),
      " of 'env': sdmApp uses these names for its own columns.",
      call. = FALSE
    )
  }
  if (!inherits(occ, "sf")) {
    stop("'occ' must be an sf object of points: see sdmApp_occurrences().",
      call. = FALSE
    )
  }
  if (!is.character(species) || length(species) != 1L ||
        !species %in% names(occ)) {
    stop("'species' must be the name of a column of 'occ'.", call. = FALSE)
  }
  pa <- occ[[species]]
  if (!is.logical(pa)) {
    pa <- suppressWarnings(as.numeric(as.character(pa)))
  }
  if (!all(pa[!is.na(pa)] %in% c(0, 1)) ||
        sum(is.na(pa)) > sum(is.na(occ[[species]]))) {
    stop("The species column '", species, "' must only contain 0 ",
      "(absence) and 1 (presence).",
      call. = FALSE
    )
  }
  occ[[species]] <- as.numeric(pa)
  known_crs <- nzchar(terra::crs(env)) && !is.na(sf::st_crs(occ))
  if (known_crs && sf::st_crs(occ) != sf::st_crs(terra::crs(env))) {
    occ <- sf::st_transform(occ, sf::st_crs(terra::crs(env)))
  }
  list(env = env, occ = occ)
}

# Stop when the predictors at the points cannot be used by a method.
check_predictors <- function(dat, predictors, method) {
  x <- dat[, predictors, drop = FALSE]
  constant <- vapply(x, function(v) length(unique(v)) < 2L, logical(1))
  if (any(constant)) {
    stop("Remove the predictor(s) with the same value at every point: ",
      paste(predictors[constant], collapse = ", "), ".",
      call. = FALSE
    )
  }
  categorical <- !vapply(x, is.numeric, logical(1))
  if (any(categorical) && method %in% c("bioclim", "domain", "mahal")) {
    stop(sdm_method_label(method), " only uses continuous predictors. ",
      "Remove: ", paste(predictors[categorical], collapse = ", "), ".",
      call. = FALSE
    )
  }
  invisible()
}

# Give the categorical layers of `env` the categories of the data a model
# was fitted on (`data`), whatever their codes. Cells of other categories,
# for which the model cannot predict, become missing.
align_categories <- function(env, data) {
  for (v in intersect(names(env), names(data))) {
    if (!is.factor(data[[v]])) next
    known <- levels(data[[v]])
    categories <- layer_categories(env[[v]])
    layer <- terra::classify(categories$codes,
      cbind(categories$id, match(categories$label, known)),
      others = NA
    )
    levels(layer) <- data.frame(id = seq_along(known), label = known)
    names(layer) <- v
    env[[v]] <- layer
  }
  env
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
fit_sdm <- function(method, train, predictors, params = list()) {
  p <- method_params(method, params)
  x <- train[, predictors, drop = FALSE]
  presences <- x[train$pa == 1, , drop = FALSE]
  switch(method,
    bioclim = dismo::bioclim(presences),
    domain = dismo::domain(presences),
    mahal = dismo::mahal(presences),
    maxent = if (p$betamultiplier == 1) {
      dismo::maxent(x = x, p = train$pa)
    } else {
      dismo::maxent(
        x = x, p = train$pa,
        args = paste0("betamultiplier=", p$betamultiplier)
      )
    },
    maxnet = {
      classes <- if (identical(p$classes, "auto")) {
        maxnet_classes(train)
      } else {
        p$classes
      }
      maxnet::maxnet(
        p = train$pa, data = x,
        f = maxnet::maxnet.formula(train$pa, x, classes = classes),
        regmult = p$regmult
      )
    },
    brt = fit_brt(x, train$pa,
      tree_complexity = p$tree_complexity,
      learning_rate = p$learning_rate, bag_fraction = p$bag_fraction,
      weights = if (isTRUE(p$balanced)) balanced_weights(train$pa)
    ),
    glm = fit_glm(x, train$pa, p$quadratic, p$balanced),
    rf = withCallingHandlers(
      randomForest::randomForest(
        x = x, y = train$pa, ntree = p$ntree,
        mtry = if (is.null(p$mtry)) {
          max(floor(ncol(x) / 3), 1)
        } else {
          min(p$mtry, ncol(x))
        },
        nodesize = p$nodesize
      ),
      warning = function(w) {
        # 0/1 response fitted as a regression on purpose, to get a
        # probability-like output.
        if (grepl("regression", conditionMessage(w))) {
          invokeRestart("muffleWarning")
        }
      }
    ),
    svm = kernlab::ksvm(pa ~ ., data = cbind(x, pa = train$pa), C = p$C),
    stop("Unknown modelling method: ", method, call. = FALSE)
  )
}

# Default settings of each method; see sdmApp_fit() for their meaning.
default_params <- function(method) {
  switch(method,
    glm = list(quadratic = FALSE, balanced = FALSE),
    maxent = list(betamultiplier = 1),
    maxnet = list(regmult = 1, classes = "auto"),
    brt = list(
      tree_complexity = 3, learning_rate = NULL, bag_fraction = 0.75,
      balanced = FALSE
    ),
    rf = list(ntree = 500, mtry = NULL, nodesize = 5),
    svm = list(C = 1),
    list()
  )
}

# The settings of a method: its defaults, replaced by `params`.
method_params <- function(method, params = list()) {
  defaults <- default_params(method)
  unknown <- setdiff(names(params), names(defaults))
  if (length(unknown)) {
    allowed <- if (length(defaults)) {
      settings <- paste(names(defaults), collapse = ", ")
      paste0(" Settings of this method: ", settings, ".")
    } else {
      " This method has no settings."
    }
    stop("Unknown setting(s) for ", sdm_method_label(method), ": ",
      paste(unknown, collapse = ", "), ".", allowed,
      call. = FALSE
    )
  }
  utils::modifyList(defaults, as.list(params))
}

# Case weights giving presences and absences (or background points) the
# same total weight, that is a prevalence of 0.5 (Barbet-Massin et al.
# 2012): presences weigh 1, absences n_presences / n_absences.
balanced_weights <- function(pa) {
  ifelse(pa == 1, 1, sum(pa == 1) / sum(pa == 0))
}

# Logistic regression, optionally with balanced case weights.
fit_glm <- function(x, pa, quadratic = FALSE, balanced = FALSE) {
  formula <- glm_formula(x, quadratic)
  case_weights <- if (isTRUE(balanced)) balanced_weights(pa)
  # model.frame() looks the weights up in the formula's environment.
  environment(formula) <- environment()
  withCallingHandlers(
    stats::glm(formula,
      data = cbind(x, pa = pa), weights = case_weights,
      family = stats::binomial()
    ),
    warning = function(w) {
      # Non-integer weights make binomial() warn; they are intended.
      if (grepl("non-integer", conditionMessage(w))) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

# Logistic regression formula: linear terms, plus squared terms of the
# numeric predictors when `quadratic` (unimodal responses).
glm_formula <- function(x, quadratic = FALSE) {
  if (!isTRUE(quadratic)) {
    return(pa ~ .)
  }
  numeric_vars <- names(x)[vapply(x, is.numeric, logical(1))]
  terms <- c(
    paste0("`", names(x), "`"),
    sprintf("I(`%s`^2)", numeric_vars)
  )
  stats::as.formula(paste("pa ~", paste(terms, collapse = " + ")))
}

# Predicted suitability for a table of predictor values, as a numeric
# vector. Used both for evaluation and (through terra::predict) for maps.
predict_sdm <- function(model, newdata, ...) {
  if (inherits(model, "glm")) {
    # No coefficient for the categories absent from the fitting data: their
    # prediction is missing.
    for (v in names(model$xlevels)) {
      newdata[[v]] <- factor(newdata[[v]], levels = model$xlevels[[v]])
    }
    out <- stats::predict(model, newdata, type = "response")
  } else if (inherits(model, "ksvm")) {
    out <- kernlab::predict(model, newdata)
  } else if (inherits(model, "randomForest")) {
    load_engine("randomForest")
    out <- stats::predict(model, newdata)
  } else if (inherits(model, "maxnet")) {
    load_engine("maxnet")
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

# Load the package holding the predict() method of a model. It is not loaded
# yet when the model was fitted in another session and read from a file.
load_engine <- function(package) {
  if (!requireNamespace(package, quietly = TRUE)) {
    stop("Predicting with this model needs the '", package, "' package: ",
      "install.packages(\"", package, "\")",
      call. = FALSE
    )
  }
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
fit_brt <- function(x, pa, tree_complexity = 3, learning_rate = NULL,
                    bag_fraction = 0.75, weights = NULL, n_trees = 2000) {
  dat <- cbind(x, pa = pa)
  shrinkage <- if (!is.null(learning_rate)) {
    learning_rate
  } else if (nrow(dat) < 250) {
    0.005
  } else {
    0.01
  }
  # gbm prints the cross-validation progress with cat().
  model <- NULL
  utils::capture.output(
    model <- suppressMessages(gbm::gbm(pa ~ .,
      data = dat, distribution = "bernoulli", n.trees = n_trees,
      interaction.depth = tree_complexity, shrinkage = shrinkage,
      bag.fraction = bag_fraction, cv.folds = 5, n.cores = 1,
      weights = weights, verbose = FALSE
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
#' Categorical predictors are layers with categories ([terra::as.factor()]).
#' The profile methods do not accept them. A `"glm"` cannot predict for a
#' category absent from its fitting data: these cells are missing from the
#' maps, and such test points from the evaluation of their fold.
#'
#' @param env A `SpatRaster` of the predictors (all its layers are used).
#'   Their names must be valid in R (see [make.names()]).
#' @param occ An `sf` object of presence (1) and absence or background (0)
#'   points, for example from [sdmApp_occurrences()].
#' @param species Name of the 0/1 column of `occ`.
#' @param method Modelling method, see Details.
#' @param k Number of random folds (ignored when `fold_ids` is given).
#' @param fold_ids Optional fold number of each row of `occ`. Points without
#'   fold (`NA`) are left out of the cross-validation; the final model
#'   still uses them.
#' @param seed Seed for the random folds, the background sample and the
#'   methods drawing random numbers (random forests, boosted regression
#'   trees, support vector machines), so that results are reproducible.
#' @param background_size Number of random cells used by the Boyce index.
#' @param uncertainty Map the standard deviation of the fold models'
#'   predictions (one more prediction per fold).
#' @param params Settings of the method, as a named list replacing its
#'   defaults (see the Settings section), for example the `best` settings
#'   found by [sdmApp_tune()].
#'
#' @return An object of class `sdmApp_fit`: a list with the `method`, the
#'   `predictors`, the fitting `data`, the per-fold `models` and
#'   `fold_metrics` (AUC, TSS and Boyce index of each fold), the pooled
#'   out-of-fold predictions `oof` and their `evaluation`, the `threshold`,
#'   the final `model`, the `settings` used, and the maps: `prediction`
#'   (suitability), `presence_absence`, `presence_probability` and, when
#'   asked for, `uncertainty` (standard deviation across fold models).
#'
#' @section Settings:
#' Profile methods have no settings. The others, with their defaults:
#' * `glm`: `quadratic = FALSE` (add squared terms of the numeric
#'   predictors, for unimodal responses) and `balanced = FALSE` (see
#'   below).
#' * `maxent`: `betamultiplier = 1` (regularization multiplier).
#' * `maxnet`: `regmult = 1` (regularization multiplier: higher values give
#'   smoother models) and `classes = "auto"` (feature classes, for example
#'   `"lq"` or `"lqh"`; `"auto"` chooses them from the number of presences:
#'   linear below 10, plus quadratic from 10, plus hinge from 15).
#' * `brt`: `tree_complexity = 3` (interaction depth), `learning_rate =
#'   NULL` (0.005 below 250 points, 0.01 otherwise), `bag_fraction = 0.75`
#'   and `balanced = FALSE`.
#' * `rf`: `ntree = 500`, `mtry = NULL` (a third of the predictors) and
#'   `nodesize = 5`.
#' * `svm`: `C = 1` (cost of constraint violations).
#'
#' With `balanced = TRUE`, presences and absences get the same total
#' weight (each absence weighs the number of presences divided by the
#' number of absences). This is recommended for presence-background data,
#' where thousands of background points would otherwise swamp the
#' presences (Barbet-Massin et al. 2012).
#'
#' @references
#' Barbet-Massin, M., Jiguet, F., Albert, C. H. and Thuiller, W. (2012).
#' Selecting pseudo-absences for species distribution models: how, where
#' and how many? *Methods in Ecology and Evolution*, 3, 327--338.
#' \doi{10.1111/j.2041-210X.2011.00172.x}
#'
#' Elith, J., Leathwick, J. R. and Hastie, T. (2008). A working guide to
#' boosted regression trees. *Journal of Animal Ecology*, 77, 802--813.
#' \doi{10.1111/j.1365-2656.2008.01390.x}
#'
#' Phillips, S. J., Anderson, R. P., Dudik, M., Schapire, R. E. and Blair,
#' M. E. (2017). Opening the black box: an open-source release of Maxent.
#' *Ecography*, 40, 887--893. \doi{10.1111/ecog.03049}
#'
#' @seealso [sdmApp_tune()] to choose the settings, [sdmApp_ensemble()],
#'   [sdmApp_project()], [sdmApp_importance()]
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
                       background_size = 5000, uncertainty = TRUE,
                       params = list()) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  input <- check_model_input(env, occ, species)
  env <- input$env
  occ <- input$occ
  setup <- cv_setup(env, occ, species, method, k, fold_ids, seed,
    background_size
  )
  dat <- setup$dat
  predictors <- names(env)
  params <- as.list(params)
  method_params(method, params)
  cv <- cv_sdm(method, setup, predictors, params)
  models <- cv$models
  fold_metrics <- cv$fold_metrics
  oof <- cv$oof

  evaluated <- !is.na(oof)
  oof_p <- oof[evaluated & dat$pa == 1]
  oof_a <- oof[evaluated & dat$pa == 0]
  evaluation <- evaluate_pa(p = oof_p, a = oof_a)
  threshold <- sdmApp_tss(oof_p, oof_a)$threshold

  set.seed(seed)
  model <- fit_sdm(method, dat, predictors, params)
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
      # The folds and Boyce background, reused by sdmApp_null().
      cv = list(
        folds = setup$folds, background = setup$background,
        coords = sf::st_coordinates(occ)[dat$row, 1:2, drop = FALSE],
        lonlat = isTRUE(sf::st_is_longlat(occ))
      ),
      settings = list(
        k = if (is.null(fold_ids)) k else n_folds(fold_ids),
        spatial = !is.null(fold_ids), seed = seed,
        background_size = background_size, n_points = nrow(occ),
        params = params
      )
    ),
    maps
  )
  class(out) <- "sdmApp_fit"
  out
}

# Number of folds, not counting the points without fold.
n_folds <- function(fold_ids) {
  length(unique(fold_ids[!is.na(fold_ids)]))
}

# Checks shared by sdmApp_fit() and sdmApp_tune(), and what they share:
# the fitting data, the folds and the background sample of the Boyce index.
cv_setup <- function(env, occ, species, method, k, fold_ids, seed,
                     background_size) {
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
  dat <- extract_predictors(env, occ, species)
  if (sum(dat$pa == 1) < 2 || sum(dat$pa == 0) < 1) {
    stop("At least two presences and one absence falling inside the ",
      "rasters are needed.",
      call. = FALSE
    )
  }
  check_predictors(dat, names(env), method)
  if (is.null(fold_ids)) {
    if (!is.numeric(k) || length(k) != 1L || is.na(k) || k < 2 ||
          k > nrow(dat)) {
      stop("'k' must be a number of folds between 2 and the number of ",
        "points (", nrow(dat), ").",
        call. = FALSE
      )
    }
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
  list(
    dat = dat, folds = folds, seed = seed,
    background = sample_cells(env, background_size, seed)
  )
}

# k-fold cross-validation of one method with one set of settings: the fold
# models, their metrics and the out-of-fold predictions.
cv_sdm <- function(method, setup, predictors, params = list()) {
  dat <- setup$dat
  folds <- setup$folds
  oof <- rep(NA_real_, nrow(dat))
  models <- list()
  metrics <- list()
  for (fold in sort(unique(folds))) {
    # Points without fold are neither in the training nor in the test set.
    is_test <- which(folds == fold)
    train <- dat[which(folds != fold), , drop = FALSE]
    test <- dat[is_test, , drop = FALSE]
    if (!any(test$pa == 1) || !any(test$pa == 0) || !any(train$pa == 1)) {
      next
    }
    # Random forests, boosted trees and SVMs draw random numbers: seed
    # every fit so that results can be reproduced.
    set.seed(setup$seed + fold)
    model <- fit_sdm(method, train, predictors, params)
    pred <- predict_sdm(model, test[, predictors, drop = FALSE])
    pres <- pred[test$pa == 1 & !is.na(pred)]
    abs <- pred[test$pa == 0 & !is.na(pred)]
    if (length(pres) == 0L || length(abs) == 0L) {
      next
    }
    oof[is_test] <- pred
    models[[length(models) + 1]] <- model
    metrics[[length(metrics) + 1]] <- data.frame(
      fold = fold,
      n_presence = length(pres),
      n_absence = length(abs),
      auc = evaluate_pa(p = pres, a = abs)@auc,
      tss = sdmApp_tss(pres, abs)$tss,
      boyce = sdmApp_boyce(predict_sdm(model, setup$background), pres)$boyce
    )
  }
  if (length(models) == 0L) {
    stop("No fold contains both presences and absences in its test set. ",
      "Use fewer folds.",
      call. = FALSE
    )
  }
  list(models = models, fold_metrics = do.call(rbind, metrics), oof = oof)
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
# warnings when there are fewer valid cells than requested. When most of the
# cells drawn are empty (small islands, for example), the sample is drawn
# among the cells with values instead, which needs to read all the layers.
sample_cells <- function(r, size, seed = 1994, ...) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  set.seed(seed)
  s <- terra::spatSample(r,
    size = min(size, terra::ncell(r)), method = "random",
    as.df = TRUE, na.rm = FALSE, ...
  )
  s <- s[stats::complete.cases(s), , drop = FALSE]
  if (nrow(s) >= size / 2 || size >= terra::ncell(r)) {
    return(s)
  }
  valid <- which(terra::values(min(!is.na(r)))[, 1] == 1)
  set.seed(seed)
  cells <- valid[sample.int(length(valid), min(size, length(valid)))]
  s <- terra::extract(r, cells)
  dots <- list(...)
  if (isTRUE(dots$xy)) s <- cbind(terra::xyFromCell(r, cells), s)
  if (isTRUE(dots$cells)) s <- cbind(cell = cells, s)
  s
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
  terra::predict(align_categories(newenv[[x$predictors]], x$data), x$model,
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
#' @param newenv A `SpatRaster` of the projection layers. Cells of a
#'   category that the fitted layers do not have are not predicted, and
#'   count as novel conditions.
#' @param uncertainty Map the uncertainty of the projection: the standard
#'   deviation across the fold models of a fit, or across the members of an
#'   ensemble (with their `agreement`, see [sdmApp_ensemble()]). For
#'   projections to future climates the spread between models is often the
#'   largest source of uncertainty.
#'
#' @return An object of class `sdmApp_projection`: a list with the
#'   projected suitability (`prediction`) and `presence_absence` (with the
#'   model's threshold), the `mess` map ([sdmApp_mess()]; for an
#'   ensemble, the minimum over its members), the percentage of the area
#'   with novel conditions (`novel_percent`) and, when asked for,
#'   `uncertainty` (and `agreement` for an ensemble). When `newenv` shares
#'   the grid of the fitted maps, also the `change` in suitability, the
#'   `range_change` map (absent, lost, gained, stable presence) and a
#'   `range_summary` table, in numbers of cells and, when the coordinate
#'   reference system is known, in km2. Prefer the areas for layers in
#'   longitude and latitude, whose cells get smaller towards the poles.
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
      extra$uncertainty <- fold_sd(
        x$models, align_categories(newenv[[x$predictors]], x$data)
      )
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
    mess = mess,
    novel_percent = novel_percent(mess)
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

# Area of the cells of a map in km2, or NULL when its coordinate reference
# system is unknown.
cell_areas <- function(r) {
  if (is.na(terra::crs(r)) || !nzchar(terra::crs(r))) {
    return(NULL)
  }
  as.vector(terra::values(terra::cellSize(r, mask = FALSE, unit = "km")))
}

# Cells, and area, lost, gained and kept between two presence/absence maps.
range_summary <- function(current, projected) {
  cur <- as.logical(terra::values(current))
  fut <- as.logical(terra::values(projected))
  ok <- !is.na(cur) & !is.na(fut)
  measures <- function(size, unit, change, digits) {
    total <- function(cells) sum(size[ok & cells])
    now <- total(cur)
    lost <- total(cur & !fut)
    gained <- total(!cur & fut)
    data.frame(
      Measure = c(
        paste0(
          c("Current range", "Projected range", "Lost", "Gained", "Stable"),
          " (", unit, ")"
        ),
        change
      ),
      Value = c(
        round(c(now, total(fut), lost, gained, total(cur & fut)), digits),
        if (now > 0) round(100 * (gained - lost) / now, 1) else NA
      )
    )
  }
  out <- measures(rep(1, length(cur)), "cells", "Range change (%)", 0)
  area <- cell_areas(current)
  if (!is.null(area)) {
    out <- rbind(
      out, measures(area, "km2", "Range change (% of area)", 1)
    )
  }
  out
}

# Percentage of the mapped area (of the cells when the coordinate reference
# system is unknown) with novel conditions.
novel_percent <- function(mess) {
  values <- as.vector(terra::values(mess))
  area <- cell_areas(mess)
  if (is.null(area)) area <- rep(1, length(values))
  ok <- !is.na(values)
  round(100 * sum(area[ok & values < 0]) / sum(area[ok]), 1)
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
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  dat <- model_data(x)
  predictors <- model_predictors(x)
  base <- predict_table(x, dat)
  set.seed(seed)
  imp <- vapply(predictors, function(v) {
    mean(vapply(seq_len(n_rep), function(i) {
      shuffled <- dat
      shuffled[[v]] <- sample(shuffled[[v]])
      r <- suppressWarnings(
        stats::cor(base, predict_table(x, shuffled), use = "na.or.complete")
      )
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
#' How the predicted suitability changes along each numeric predictor.
#'
#' Two kinds of curves are available. *Marginal* curves (the default) vary
#' one predictor over its observed range while the others are held at
#' their median (first value for factors). *Partial dependence* curves
#' (Friedman 2001) set the predictor to each value in turn for a sample of
#' the fitting points, keeping their observed values of the other
#' predictors, and average the predictions. They reflect combinations of
#' conditions that actually occur, which matters when predictors are
#' correlated or interact (random forests, boosted trees), while the
#' median combination of marginal curves may not exist.
#'
#' @param x An `sdmApp_fit` or `sdmApp_ensemble` object.
#' @param n Number of points of each curve.
#' @param type `"marginal"` or `"partial"`.
#' @param sample Number of fitting points averaged over by partial
#'   dependence curves (all of them when fewer).
#' @param seed Seed of the sample of points.
#'
#' @return A data frame with the `variable`, its `value` and the
#'   `prediction`.
#'
#' @references Friedman, J. H. (2001). Greedy function approximation: a
#'   gradient boosting machine. *The Annals of Statistics*, 29,
#'   1189--1232. \doi{10.1214/aos/1013203451}
#' @export
sdmApp_response <- function(x, n = 100, type = c("marginal", "partial"),
                            sample = 500, seed = 1994) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  type <- match.arg(type)
  predictors <- model_predictors(x)
  dat <- model_data(x)[, predictors, drop = FALSE]
  numeric_vars <- predictors[vapply(dat, is.numeric, logical(1))]
  if (type == "partial") {
    if (nrow(dat) > sample) {
      set.seed(seed)
      dat <- dat[sort(sample.int(nrow(dat), sample)), , drop = FALSE]
    }
    curves <- lapply(numeric_vars, function(v) {
      values <- seq(min(dat[[v]]), max(dat[[v]]), length.out = n)
      grid <- dat[rep(seq_len(nrow(dat)), times = n), , drop = FALSE]
      grid[[v]] <- rep(values, each = nrow(dat))
      pred <- predict_table(x, grid)
      by_value <- rep(seq_len(n), each = nrow(dat))
      data.frame(
        variable = v,
        value = values,
        prediction = as.numeric(tapply(pred, by_value, mean))
      )
    })
    return(do.call(rbind, curves))
  }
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
    s$Value <- format(s$Value, drop0trailing = TRUE, scientific = FALSE)
    print(s, row.names = FALSE)
  }
  cat(
    "Area with novel conditions (MESS < 0):",
    paste0(x$novel_percent, "%\n")
  )
  invisible(x)
}

#' Default grid of settings to tune
#'
#' The settings compared by [sdmApp_tune()] when no grid is given, chosen
#' to span the usual range of each method (see the Settings section of
#' [sdmApp_fit()]).
#'
#' @param method A modelling method with settings (all but the profile
#'   methods `"bioclim"`, `"domain"` and `"mahal"`).
#' @param n_predictors Number of predictors, which bounds `mtry` for random
#'   forests.
#'
#' @return A data frame with one row per combination of settings.
#' @examples
#' sdmApp_tuning_grid("maxnet")
#' sdmApp_tuning_grid("rf", n_predictors = 4)
#' @export
sdmApp_tuning_grid <- function(method, n_predictors = 3) {
  grid <- switch(method,
    glm = expand.grid(quadratic = c(FALSE, TRUE)),
    maxent = expand.grid(betamultiplier = c(0.5, 1, 2, 4)),
    maxnet = expand.grid(
      regmult = c(0.5, 1, 2, 4), classes = c("l", "lq", "lqh"),
      stringsAsFactors = FALSE
    ),
    brt = expand.grid(
      tree_complexity = c(1, 3, 5), learning_rate = c(0.005, 0.01)
    ),
    rf = expand.grid(
      mtry = seq_len(min(n_predictors, 6)), nodesize = c(5, 20)
    ),
    svm = expand.grid(C = c(0.25, 1, 4, 16)),
    NULL
  )
  if (is.null(grid)) {
    stop(sdm_method_label(method), " has no settings to tune.",
      call. = FALSE
    )
  }
  grid
}

#' Tune the settings of a model by cross-validation
#'
#' Fits a method with every combination of settings of a grid, with the
#' same folds and background sample as [sdmApp_fit()], and compares them
#' with their mean cross-validated AUC, TSS and Boyce index. Choosing
#' settings this way, rather than relying on defaults, avoids over- or
#' under-fitted models (Radosavljevic and Anderson 2014; Muscarella et al.
#' 2014); with spatial folds it favours models that transfer to new areas.
#'
#' @inheritParams sdmApp_fit
#' @param grid A data frame of settings, one combination per row (see the
#'   Settings section of [sdmApp_fit()]); by default
#'   [sdmApp_tuning_grid()].
#' @param metric The metric choosing the `best` settings: `"auc"`, `"tss"`
#'   or `"boyce"` (highest mean).
#' @param cores Number of CPU cores: the settings are compared in parallel
#'   when greater than 1. Every model is seeded, so the results do not
#'   depend on the number of cores.
#'
#' @return An object of class `sdmApp_tuning`: a list with the `method`,
#'   the `metric`, the `results` (the grid with the mean and standard
#'   deviation of each metric, best first) and the `best` settings, a list
#'   to pass to the `params` argument of [sdmApp_fit()].
#'
#' @references
#' Muscarella, R., Galante, P. J., Soley-Guardia, M., Boria, R. A., Kass,
#' J. M., Uriarte, M. and Anderson, R. P. (2014). ENMeval: an R package for
#' conducting spatially independent evaluations and estimating optimal
#' model complexity for Maxent ecological niche models. *Methods in Ecology
#' and Evolution*, 5, 1198--1205. \doi{10.1111/2041-210X.12261}
#'
#' Radosavljevic, A. and Anderson, R. P. (2014). Making better Maxent
#' models of species distributions: complexity, overfitting and evaluation.
#' *Journal of Biogeography*, 41, 629--643. \doi{10.1111/jbi.12227}
#'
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
#'   tuning <- sdmApp_tune(env, occ, "Faidherbia.albida",
#'     method = "glm", k = 3
#'   )
#'   tuning
#'   fit <- sdmApp_fit(env, occ, "Faidherbia.albida",
#'     method = "glm", k = 3, params = tuning$best
#'   )
#' }
#' }
#' @export
sdmApp_tune <- function(env, occ, species, method, grid = NULL, k = 5,
                        fold_ids = NULL, seed = 1994,
                        background_size = 5000,
                        metric = c("auc", "tss", "boyce"), cores = 1) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  metric <- match.arg(metric)
  if (is.null(grid)) {
    grid <- sdmApp_tuning_grid(method, n_predictors = terra::nlyr(env))
  }
  grid <- as.data.frame(grid, stringsAsFactors = FALSE)
  if (nrow(grid) == 0L) {
    stop("'grid' has no rows.", call. = FALSE)
  }
  method_params(method, as.list(grid[1, , drop = FALSE]))
  input <- check_model_input(env, occ, species)
  env <- input$env
  setup <- cv_setup(env, input$occ, species, method, k, fold_ids, seed,
    background_size
  )
  predictors <- names(env)
  rows <- sdm_lapply(
    lapply(seq_len(nrow(grid)), function(i) as.list(grid[i, , drop = FALSE])),
    tune_one,
    cores = cores, method = method, setup = setup, predictors = predictors
  )
  results <- cbind(grid, do.call(rbind, rows))
  results <- results[order(-results[[metric]]), , drop = FALSE]
  rownames(results) <- NULL
  best <- as.list(results[1, names(grid), drop = FALSE])
  out <- list(
    method = method, metric = metric, results = results, best = best,
    settings = list(
      k = if (is.null(fold_ids)) k else n_folds(fold_ids),
      spatial = !is.null(fold_ids), seed = seed,
      background_size = background_size
    )
  )
  class(out) <- "sdmApp_tuning"
  out
}

#' @export
print.sdmApp_tuning <- function(x, ...) {
  cat(
    "sdmApp tuning:", sdm_method_label(x$method), "-",
    nrow(x$results), "settings compared by mean", toupper(x$metric), "\n\n"
  )
  print(utils::head(x$results, 10), digits = 3, row.names = FALSE)
  if (nrow(x$results) > 10) {
    cat("...", nrow(x$results) - 10, "more rows\n")
  }
  best <- vapply(x$best, function(v) format(v), "")
  best <- paste(names(best), best, sep = " = ", collapse = ", ")
  cat("\nBest settings:", best, "\n")
  invisible(x)
}

#' Null-model significance of a model
#'
#' Tests whether a model predicts better than chance. The presence/absence
#' labels of the fitting points are shuffled, which breaks the link between
#' the species and the environment while keeping the points, their spatial
#' and environmental structure, the method, its settings and the
#' cross-validation folds. The model is cross-validated `n` times on
#' shuffled labels, giving null distributions of the mean AUC, TSS and
#' Boyce index, against which the observed values are compared (Raes and
#' ter Steege 2007; Bohl et al. 2019). With few presences or clustered
#' data, models can score well by chance: this tells whether the observed
#' score is unusual.
#'
#' @param x An `sdmApp_fit` object.
#' @param n Number of null models (shuffles).
#' @param seed Seed of the shuffles.
#' @param cores Number of CPU cores: the null models are fitted in parallel
#'   when greater than 1, with the same results.
#'
#' @return An object of class `sdmApp_null`: a list with the `method`, the
#'   `null` metrics (one row per null model), and a `summary` table giving,
#'   for each metric, the `observed` value, the mean and standard deviation
#'   of the null values, the `z` score ((observed - null mean) / null
#'   standard deviation) and the one-sided `p_value`, the share of null
#'   models scoring at least as well, counting the observed model
#'   ((1 + number of null values >= observed) / (n + 1)).
#'
#' @references
#' Bohl, C. L., Kass, J. M. and Anderson, R. P. (2019). A new null model
#' approach to quantify performance and significance for ecological niche
#' models of species distributions. *Journal of Biogeography*, 46,
#' 1101--1111. \doi{10.1111/jbi.13573}
#'
#' Raes, N. and ter Steege, H. (2007). A null-model for significance
#' testing of presence-only species distribution models. *Ecography*, 30,
#' 727--736. \doi{10.1111/j.2007.0906-7590.05041.x}
#'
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
#'   sdmApp_null(fit, n = 19)
#' }
#' }
#' @export
sdmApp_null <- function(x, n = 99, seed = 1994, cores = 1) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  if (!inherits(x, "sdmApp_fit")) {
    stop("'x' must be a model fitted with sdmApp_fit().", call. = FALSE)
  }
  if (is.null(x$cv)) {
    stop("Refit the model with this version of sdmApp: it lacks its ",
      "cross-validation folds.",
      call. = FALSE
    )
  }
  if (!is.numeric(n) || length(n) != 1L || n < 1) {
    stop("'n' must be a positive number of null models.", call. = FALSE)
  }
  params <- x$settings$params
  if (is.null(params)) {
    params <- list()
  }
  set.seed(seed)
  shuffles <- lapply(seq_len(n), function(i) sample(x$data$pa))
  null <- sdm_lapply(
    lapply(seq_len(n), function(i) list(pa = shuffles[[i]], seed = seed + i)),
    null_one,
    cores = cores, fit = x[c("method", "predictors", "data", "cv")],
    params = params
  )
  null <- do.call(rbind, null)
  observed <- c(
    auc = mean(x$fold_metrics$auc), tss = mean(x$fold_metrics$tss),
    boyce = mean(x$fold_metrics$boyce, na.rm = TRUE)
  )
  summary <- do.call(rbind, lapply(names(observed), function(metric) {
    values <- null[[metric]]
    values <- values[is.finite(values)]
    obs <- observed[[metric]]
    data.frame(
      metric = metric,
      observed = obs,
      null_mean = if (length(values)) mean(values) else NA_real_,
      null_sd = if (length(values) > 1) stats::sd(values) else NA_real_,
      z = if (length(values) > 1 && stats::sd(values) > 0) {
        (obs - mean(values)) / stats::sd(values)
      } else {
        NA_real_
      },
      p_value = (1 + sum(values >= obs)) / (length(values) + 1),
      n = length(values)
    )
  }))
  out <- list(method = x$method, null = null, summary = summary, n = n)
  class(out) <- "sdmApp_null"
  out
}

#' @export
print.sdmApp_null <- function(x, ...) {
  cat(
    "sdmApp null models:", sdm_method_label(x$method), "-", x$n,
    "models fitted on shuffled presence/absence labels\n\n"
  )
  s <- x$summary
  s$metric <- c(auc = "AUC", tss = "TSS (max)", boyce = "Boyce index")[
    s$metric
  ]
  print(s, digits = 3, row.names = FALSE)
  cat("\np_value: share of null models scoring at least as well.\n")
  invisible(x)
}

# Parallel computing ------------------------------------------------------

# lapply() over `tasks`, on `cores` CPU cores when greater than 1 (a PSOCK
# cluster, which works on every system). `fun` must be a function of the
# package, so that workers find it in its namespace; the other arguments
# are sent to every worker and must not be named like the arguments of
# parallel::clusterApply() (`cl`, `x`, `fun`).
sdm_lapply <- function(tasks, fun, ..., cores = 1) {
  bad_cores <- !is.numeric(cores) || length(cores) != 1L || is.na(cores) ||
    cores < 1
  if (bad_cores) {
    stop("'cores' must be a positive number of CPU cores.", call. = FALSE)
  }
  cores <- min(as.integer(cores), length(tasks), parallel::detectCores())
  if (cores <= 1L) {
    return(lapply(tasks, fun, ...))
  }
  cluster <- parallel::makePSOCKcluster(cores)
  on.exit(parallel::stopCluster(cluster), add = TRUE)
  parallel::parLapply(cluster, tasks, fun, ...)
}

# One row of a tuning grid: mean and SD of the cross-validated metrics.
tune_one <- function(params, method, setup, predictors) {
  m <- cv_sdm(method, setup, predictors, params)$fold_metrics
  data.frame(
    auc = mean(m$auc), auc_sd = stats::sd(m$auc),
    tss = mean(m$tss), tss_sd = stats::sd(m$tss),
    boyce = mean(m$boyce, na.rm = TRUE),
    boyce_sd = stats::sd(m$boyce, na.rm = TRUE)
  )
}

# One null model: the fit cross-validated on shuffled labels.
null_one <- function(shuffle, fit, params) {
  dat <- fit$data
  dat$pa <- shuffle$pa
  setup <- list(
    dat = dat, folds = fit$cv$folds, seed = shuffle$seed,
    background = fit$cv$background
  )
  m <- tryCatch(
    cv_sdm(fit$method, setup, fit$predictors, params)$fold_metrics,
    error = function(e) NULL
  )
  if (is.null(m)) {
    return(data.frame(auc = NA_real_, tss = NA_real_, boyce = NA_real_))
  }
  data.frame(
    auc = mean(m$auc), tss = mean(m$tss),
    boyce = mean(m$boyce, na.rm = TRUE)
  )
}

#' Compare fitted models
#'
#' A table comparing models fitted with [sdmApp_fit()]: the mean and
#' standard deviation of their cross-validated AUC, TSS and Boyce index,
#' their number of predictors, folds and settings. Models are compared
#' fairly only when they share the same occurrences and folds, which the
#' table shows.
#'
#' @param fits A list of `sdmApp_fit` objects (`NULL` elements are
#'   dropped). Names, when given, label the models; otherwise their method
#'   is used.
#' @param metric The metric ordering the models (highest mean first):
#'   `"auc"`, `"tss"` or `"boyce"`.
#'
#' @return A data frame with one row per model.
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
#'   glm <- sdmApp_fit(env, occ, "Faidherbia.albida",
#'     method = "glm", k = 3, uncertainty = FALSE
#'   )
#'   bioclim <- sdmApp_fit(env, occ, "Faidherbia.albida",
#'     method = "bioclim", k = 3, uncertainty = FALSE
#'   )
#'   sdmApp_compare(list(glm, bioclim))
#' }
#' }
#' @export
sdmApp_compare <- function(fits, metric = c("auc", "tss", "boyce")) {
  metric <- match.arg(metric)
  fits <- Filter(Negate(is.null), fits)
  if (length(fits) == 0L) {
    stop("'fits' contains no fitted model.", call. = FALSE)
  }
  if (!all(vapply(fits, inherits, logical(1), "sdmApp_fit"))) {
    stop("'fits' must be a list of models fitted with sdmApp_fit().",
      call. = FALSE
    )
  }
  labels <- names(fits)
  if (is.null(labels)) {
    labels <- rep("", length(fits))
  }
  methods <- vapply(fits, function(f) sdm_method_label(f$method), "")
  labels[!nzchar(labels)] <- methods[!nzchar(labels)]
  rows <- lapply(fits, function(f) {
    m <- f$fold_metrics
    s <- f$settings
    params <- s$params
    data.frame(
      auc = mean(m$auc), auc_sd = stats::sd(m$auc),
      tss = mean(m$tss), tss_sd = stats::sd(m$tss),
      boyce = mean(m$boyce, na.rm = TRUE),
      boyce_sd = stats::sd(m$boyce, na.rm = TRUE),
      predictors = length(f$predictors),
      points = nrow(f$data),
      folds = if (isTRUE(s$spatial)) {
        paste(s$k, "blocks")
      } else {
        paste(s$k, "random")
      },
      settings = if (length(params)) {
        paste(names(params), vapply(params, format, ""),
          sep = " = ",
          collapse = ", "
        )
      } else {
        "defaults"
      }
    )
  })
  out <- cbind(model = labels, method = vapply(fits, `[[`, "", "method"),
    do.call(rbind, rows)
  )
  out <- out[order(-out[[metric]]), , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' Spatial sorting bias of cross-validation folds
#'
#' Measures, for each cross-validation fold of a model, whether the test
#' presences lie closer to the training presences than the test absences
#' do (Hijmans 2012). When they do, a model can score a high AUC merely by
#' telling places near known presences from places far from them, without
#' learning anything about the environment: the AUC is then inflated.
#'
#' For each fold, the distance from every test presence to the nearest
#' training presence, and from every test absence to the nearest training
#' presence, are computed (great-circle distances for geographic
#' coordinates). The spatial sorting bias is the ratio of their means:
#' close to 1, the evaluation is not biased by distance; well below 1 (for
#' example under 0.5), test presences are much closer to training data
#' than test absences, which is typical of random folds with clustered
#' presences. Spatial blocks or environmental folds reduce the bias.
#'
#' @param x An `sdmApp_fit` object.
#'
#' @return A data frame with one row per fold: the mean distance (in
#'   metres for geographic coordinates, map units otherwise) from the test
#'   presences (`presence_distance`) and test absences
#'   (`absence_distance`) to the nearest training presence, and their ratio
#'   `ssb`.
#'
#' @references Hijmans, R. J. (2012). Cross-validation of species
#'   distribution models: removing spatial sorting bias and calibration
#'   with a null model. *Ecology*, 93, 679--688.
#'   \doi{10.1890/11-0826.1}
#'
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
#'   sdmApp_ssb(fit)
#' }
#' }
#' @export
sdmApp_ssb <- function(x) {
  if (!inherits(x, "sdmApp_fit")) {
    stop("'x' must be a model fitted with sdmApp_fit().", call. = FALSE)
  }
  if (is.null(x$cv$coords)) {
    stop("Refit the model with this version of sdmApp: it lacks the ",
      "coordinates of its points.",
      call. = FALSE
    )
  }
  xy <- x$cv$coords
  pa <- x$data$pa
  folds <- x$cv$folds
  rows <- lapply(sort(unique(folds)), function(fold) {
    test <- folds %in% fold
    train_p <- xy[!is.na(folds) & !test & pa == 1, , drop = FALSE]
    test_p <- xy[test & pa == 1, , drop = FALSE]
    test_a <- xy[test & pa == 0, , drop = FALSE]
    if (nrow(train_p) == 0L || nrow(test_p) == 0L || nrow(test_a) == 0L) {
      return(NULL)
    }
    nearest <- function(from) {
      d <- terra::distance(from, train_p, lonlat = x$cv$lonlat)
      apply(d, 1, min)
    }
    dp <- mean(nearest(test_p))
    da <- mean(nearest(test_a))
    data.frame(
      fold = fold, presence_distance = dp, absence_distance = da,
      ssb = if (da > 0) dp / da else NA_real_
    )
  })
  out <- do.call(rbind, rows)
  if (is.null(out)) {
    stop("No fold has training presences and test presences and absences.",
      call. = FALSE
    )
  }
  out
}
