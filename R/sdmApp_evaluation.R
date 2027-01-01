#' True skill statistic
#'
#' Computes the true skill statistic (TSS = sensitivity + specificity - 1,
#' Allouche et al. 2006) of a model from its predictions at presence and
#' absence (or background) points, at the threshold that maximises it.
#' Unlike Cohen's kappa, the TSS does not depend on prevalence.
#'
#' @param presence Numeric vector: predictions at presence points.
#' @param absence Numeric vector: predictions at absence or background
#'   points.
#'
#' @return A list with `tss` (the maximum TSS, between -1 and 1),
#'   `threshold` (the prediction value giving it), `sensitivity` and
#'   `specificity` at that threshold.
#'
#' @references Allouche, O., Tsoar, A. and Kadmon, R. (2006). Assessing the
#'   accuracy of species distribution models: prevalence, kappa and the true
#'   skill statistic (TSS). *Journal of Applied Ecology*, 43(6), 1223--1232.
#'   \doi{10.1111/j.1365-2664.2006.01214.x}
#'
#' @seealso [sdmApp_boyce()] for presence-only evaluation.
#' @export
#'
#' @examples
#' set.seed(1)
#' sdmApp_tss(presence = runif(50, 0.4, 1), absence = runif(200, 0, 0.6))
sdmApp_tss <- function(presence, absence) {
  presence <- presence[is.finite(presence)]
  absence <- absence[is.finite(absence)]
  if (length(presence) == 0L || length(absence) == 0L) {
    stop("'presence' and 'absence' need at least one finite value each.",
      call. = FALSE
    )
  }
  thresholds <- sort(unique(c(presence, absence)))
  sens <- vapply(thresholds, function(t) mean(presence >= t), numeric(1))
  spec <- vapply(thresholds, function(t) mean(absence < t), numeric(1))
  tss <- sens + spec - 1
  best <- which.max(tss)
  list(
    tss = tss[[best]],
    threshold = thresholds[[best]],
    sensitivity = sens[[best]],
    specificity = spec[[best]]
  )
}

#' Continuous Boyce index
#'
#' Evaluates a habitat suitability model with presence data only (Boyce et
#' al. 2002; Hirzel et al. 2006). A window moves along the range of
#' predicted suitability; in each position the ratio of the share of
#' presences to the share of the study area (the predicted-to-expected, P/E,
#' ratio) is computed. The index is the Spearman correlation between the P/E
#' ratio and suitability: close to 1 for a model whose suitability increases
#' with the actual frequency of presences, around 0 for a random model, and
#' negative for a counter-predictive one. The computation follows
#' `ecospat::ecospat.boyce()` (Di Cola et al. 2017) with its default
#' settings.
#'
#' @param suitability Predicted suitability over the study area: a numeric
#'   vector (for example a sample of raster cells) or a single-layer
#'   [terra::SpatRaster-class].
#' @param presence Predicted suitability at the presence points: a numeric
#'   vector. When `suitability` is a SpatRaster, a two-column matrix or data
#'   frame of presence coordinates is also accepted.
#' @param window Width of the moving window. By default a tenth of the
#'   range of `suitability`.
#' @param resolution Number of window positions.
#'
#' @return A list with `boyce` (the index), and `suitability` and `pe_ratio`,
#'   the window centres and their P/E ratios (to plot the P/E curve).
#'
#' @references
#' Boyce, M. S., Vernier, P. R., Nielsen, S. E. and Schmiegelow, F. K. A.
#' (2002). Evaluating resource selection functions. *Ecological Modelling*,
#' 157(2--3), 281--300. \doi{10.1016/S0304-3800(02)00200-4}
#'
#' Hirzel, A. H., Le Lay, G., Helfer, V., Randin, C. and Guisan, A. (2006).
#' Evaluating the ability of habitat suitability models to predict species
#' presences. *Ecological Modelling*, 199(2), 142--152.
#' \doi{10.1016/j.ecolmodel.2006.05.017}
#'
#' Di Cola, V. et al. (2017). ecospat: an R package to support spatial
#' analyses and modeling of species niches and distributions. *Ecography*,
#' 40(6), 774--787. \doi{10.1111/ecog.02671}
#'
#' @seealso [sdmApp_tss()].
#' @export
#'
#' @examples
#' set.seed(1)
#' area <- runif(5000)
#' # Presences more frequent where suitability is high: index close to 1.
#' presence <- sample(area, 200, prob = area^2)
#' sdmApp_boyce(area, presence)$boyce
#' # Presences at random: index close to 0.
#' sdmApp_boyce(area, sample(area, 200))$boyce
sdmApp_boyce <- function(suitability, presence, window = NULL,
                         resolution = 100) {
  if (inherits(suitability, "SpatRaster")) {
    if (is.matrix(presence) || is.data.frame(presence)) {
      presence <- terra::extract(suitability, as.matrix(presence[, 1:2]))[, 1]
    }
    suitability <- as.numeric(terra::values(suitability, na.rm = TRUE))
  }
  suitability <- suitability[is.finite(suitability)]
  presence <- presence[is.finite(presence)]
  if (length(suitability) < 2L || length(presence) == 0L) {
    stop("'suitability' needs at least two values and 'presence' at least ",
      "one.",
      call. = FALSE
    )
  }
  if (is.null(window)) {
    window <- (max(suitability) - min(suitability)) / 10
  }
  lo <- min(suitability, presence)
  hi <- max(suitability, presence)
  starts <- seq(lo, hi - window, by = (hi - lo - window) / resolution)
  # As in ecospat: widen the last window so that the maximum is included.
  starts[resolution + 1] <- starts[resolution + 1] + 1
  ends <- starts + window

  pe <- vapply(seq_along(starts), function(i) {
    p <- mean(presence >= starts[i] & presence <= ends[i])
    e <- mean(suitability >= starts[i] & suitability <= ends[i])
    round(p / e, 10)
  }, numeric(1))
  centres <- (starts + ends) / 2
  centres[length(centres)] <- centres[length(centres)] - 1

  keep <- !is.nan(pe)
  pe <- pe[keep]
  starts <- starts[keep]
  centres <- centres[keep]
  if (length(pe) < 2L) {
    return(list(boyce = NA_real_, suitability = centres, pe_ratio = pe))
  }
  # Drop runs of identical ratios (flat stretches with no information).
  r <- seq_along(pe)[pe != c(pe[-1], TRUE)]
  boyce <- suppressWarnings(
    stats::cor(pe[r], starts[r], method = "spearman")
  )
  list(boyce = boyce, suitability = centres, pe_ratio = pe)
}

#' Variance inflation factors of environmental predictors
#'
#' Measures the collinearity among environmental predictors with the
#' variance inflation factor (VIF), and selects a subset of predictors by
#' removing, one at a time, the predictor with the highest VIF until all
#' are below `threshold` (the stepwise procedure of `usdm::vifstep()`,
#' Naimi et al. 2014). Collinear predictors make model coefficients
#' unstable and projections to new conditions unreliable (Dormann et al.
#' 2013).
#'
#' The VIF of predictor \eqn{j} is \eqn{1 / (1 - R_j^2)}, where \eqn{R_j^2}
#' is the coefficient of determination of the regression of \eqn{j} on the
#' other predictors. Perfectly collinear predictors, and predictors that do
#' not vary, get an infinite VIF. Categorical predictors have no VIF and are
#' left out.
#'
#' @param env A [terra::SpatRaster-class] (or [raster::Raster-class]) of
#'   predictors, or a data frame of predictor values.
#' @param threshold Predictors are removed while the largest VIF exceeds
#'   this value. 10 is a common choice; 5 is stricter.
#' @param size Number of raster cells sampled to compute the correlations.
#' @param seed Random seed for the cell sample.
#'
#' @return A data frame with one row per continuous predictor: its VIF with all
#'   predictors (`vif`), its VIF among the retained predictors
#'   (`vif_selected`, `NA` for removed ones), whether it is kept, and the
#'   step at which it was removed.
#'
#' @references
#' Dormann, C. F. et al. (2013). Collinearity: a review of methods to deal
#' with it and a simulation study evaluating their performance.
#' *Ecography*, 36(1), 27--46. \doi{10.1111/j.1600-0587.2012.07348.x}
#'
#' Naimi, B., Hamm, N. A. S., Groen, T. A., Skidmore, A. K. and Toxopeus,
#' A. G. (2014). Where is positional uncertainty a problem for species
#' distribution modelling? *Ecography*, 37(2), 191--203.
#' \doi{10.1111/j.1600-0587.2013.00205.x}
#'
#' @export
#'
#' @examples
#' env <- terra::rast(system.file("extdata",
#'   c("bio1.tif", "bio5.tif", "bio6.tif", "bio12.tif", "Elev.tif"),
#'   package = "sdmApp"
#' ))
#' sdmApp_vif(env)
sdmApp_vif <- function(env, threshold = 10, size = 10000, seed = 1) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  if (!is.numeric(threshold) || length(threshold) != 1L || threshold < 1) {
    stop("'threshold' must be a single number of at least 1.", call. = FALSE)
  }
  if (inherits(env, "Raster")) {
    env <- terra::rast(env)
  }
  if (inherits(env, "SpatRaster")) {
    if (all(terra::is.factor(env))) {
      stop("At least two continuous predictors are needed.", call. = FALSE)
    }
    env <- env[[which(!terra::is.factor(env))]]
    set.seed(seed)
    # Cells with missing values are dropped below.
    values <- terra::spatSample(env,
      size = min(size, terra::ncell(env)),
      method = "random", na.rm = FALSE, as.df = TRUE
    )
  } else if (is.data.frame(env)) {
    values <- env
  } else {
    stop("'env' must be a SpatRaster, Raster* or data frame.", call. = FALSE)
  }
  numeric_vars <- vapply(values, is.numeric, logical(1))
  values <- values[, numeric_vars, drop = FALSE]
  values <- values[stats::complete.cases(values), , drop = FALSE]
  if (ncol(values) < 2L) {
    stop("At least two continuous predictors are needed.", call. = FALSE)
  }
  vif_of <- function(vars) {
    if (length(vars) == 1L) {
      return(stats::setNames(1, vars))
    }
    x <- as.matrix(values[, vars, drop = FALSE])
    v <- vapply(seq_along(vars), function(j) {
      y <- x[, j]
      if (all(y == y[1])) {
        return(Inf)
      }
      fit <- stats::lm.fit(cbind(1, x[, -j, drop = FALSE]), y)
      r2 <- 1 - sum(fit$residuals^2) / sum((y - mean(y))^2)
      if (r2 >= 1 - 1e-12) Inf else 1 / (1 - r2)
    }, numeric(1))
    stats::setNames(v, vars)
  }

  all_vif <- vif_of(names(values))
  kept <- names(values)
  removed_step <- stats::setNames(rep(NA_integer_, length(kept)), kept)
  step <- 0L
  repeat {
    v <- vif_of(kept)
    if (max(v) <= threshold || length(kept) <= 1L) {
      break
    }
    step <- step + 1L
    drop <- names(v)[which.max(v)]
    removed_step[[drop]] <- step
    kept <- setdiff(kept, drop)
  }
  final <- vif_of(kept)
  data.frame(
    variable = names(values),
    vif = unname(all_vif),
    vif_selected = unname(final[names(values)]),
    keep = names(values) %in% kept,
    removed_at_step = unname(removed_step),
    row.names = NULL
  )
}
