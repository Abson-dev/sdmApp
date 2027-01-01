#' ODMAP protocol of an analysis
#'
#' Starts the ODMAP protocol (Overview, Data, Model, Assessment, Prediction:
#' Zurell et al. 2020), the standard for reporting species distribution
#' models in publications. The elements that can be read from the models are
#' filled in; the others are listed as left to complete, as they need the
#' knowledge of the authors (hypotheses, sampling design, sources of the
#' data, ...).
#'
#' Only facts recorded in the objects are written. Read every element before
#' publishing: in particular, the function cannot know whether zeros are
#' true absences or background points, nor how the predictors were made.
#'
#' The first four columns, written to a CSV file, are in the format that the
#' ODMAP web application of the authors of the protocol imports, to complete
#' the protocol there.
#'
#' @param x A model ([sdmApp_fit()]), a list of models, or an ensemble
#'   ([sdmApp_ensemble()]).
#' @param projection Optional projection of `x` ([sdmApp_project()]).
#' @param info Optional named character vector (or list) of elements to fill
#'   in or replace, named after their `id`, for example
#'   `c(o_authorship_1 = "Title of the study")`.
#'
#' @return A data frame of class `sdmApp_odmap` with one row per element of
#'   the protocol: its `section`, `subsection`, `element`, `Value` (empty
#'   when left to complete) and `id`.
#'
#' @references Zurell, D., Franklin, J., Koenig, C., et al. (2020). A
#'   standard protocol for reporting species distribution models.
#'   *Ecography*, 43, 1261--1277. \doi{10.1111/ecog.04960}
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
#'   odmap <- sdmApp_odmap(fit, info = c(
#'     o_authorship_1 = "Faidherbia albida in Niakhar",
#'     o_location_1 = "Niakhar, Senegal"
#'   ))
#'   odmap
#'   # To complete it in a spreadsheet or in the ODMAP web application:
#'   utils::write.csv(odmap[, 1:4], file.path(tempdir(), "odmap.csv"),
#'     row.names = FALSE
#'   )
#' }
#' }
#' @export
sdmApp_odmap <- function(x, projection = NULL, info = NULL) {
  ensemble <- if (inherits(x, "sdmApp_ensemble")) x
  fits <- if (!is.null(ensemble)) {
    x$members
  } else if (inherits(x, "sdmApp_fit")) {
    list(x)
  } else {
    x
  }
  is_fit <- vapply(fits, inherits, logical(1), what = "sdmApp_fit")
  if (!is.list(fits) || length(fits) == 0L || !all(is_fit)) {
    stop("'x' must be a model fitted with sdmApp_fit(), a list of them or ",
      "an ensemble.",
      call. = FALSE
    )
  }
  if (!is.null(projection) && !inherits(projection, "sdmApp_projection")) {
    stop("'projection' must be the result of sdmApp_project().",
      call. = FALSE
    )
  }

  out <- odmap_elements()
  values <- c(
    odmap_overview(fits, ensemble),
    odmap_data(fits, projection),
    odmap_model(fits, ensemble),
    odmap_results(fits, ensemble, projection)
  )
  info <- unlist(info)
  unknown <- setdiff(names(info), out$id)
  if (length(info) > 0 && (is.null(names(info)) || length(unknown) > 0)) {
    stop("'info' must be named after elements of the protocol (the 'id' ",
      "column). Unknown: ", paste(unknown, collapse = ", "), ".",
      call. = FALSE
    )
  }
  values[names(info)] <- info
  found <- match(out$id, names(values))
  out$Value <- ifelse(is.na(found), "", unname(unlist(values))[found])
  out <- out[, c("section", "subsection", "element", "Value", "id")]
  class(out) <- c("sdmApp_odmap", "data.frame")
  out
}

#' @export
print.sdmApp_odmap <- function(x, ...) {
  # A subset of the columns is an ordinary data frame.
  if (!all(c("section", "element", "Value", "id") %in% names(x))) {
    return(NextMethod())
  }
  done <- nzchar(x$Value)
  cat("ODMAP protocol: ", sum(done), " of ", nrow(x),
    " elements filled in\n",
    sep = ""
  )
  for (section in unique(x$section)) {
    cat("\n", section, "\n", sep = "")
    s <- x[x$section == section, ]
    filled <- s[nzchar(s$Value), ]
    lines <- sprintf("%s: %s", filled$element, filled$Value)
    cat(strwrap(lines, indent = 2, exdent = 4), sep = "\n")
    left <- s[!nzchar(s$Value), ]
    if (nrow(left) > 0) {
      cat(strwrap(
        paste("To complete:", paste(
          sprintf("%s (%s)", left$element, left$id),
          collapse = ", "
        )),
        indent = 2, exdent = 4
      ), sep = "\n")
    }
  }
  invisible(x)
}

# The elements of the protocol, with the identifiers used by the ODMAP web
# application.
odmap_elements <- function() {
  group <- function(section, subsection, id, elements) {
    data.frame(
      section = section, subsection = subsection, element = elements,
      id = paste0(id, "_", seq_along(elements)), stringsAsFactors = FALSE
    )
  }
  scale <- c(
    "Spatial extent", "Spatial resolution", "Temporal extent",
    "Temporal resolution"
  )
  rbind(
    group("Overview", "Authorship", "o_authorship", c(
      "Study title", "Author names", "Contact ", "Study link"
    )),
    group("Overview", "Model objective", "o_objective", c(
      "Model objective", "Target output"
    )),
    group("Overview", "Focal Taxon", "o_taxon", "Focal Taxon"),
    group("Overview", "Location", "o_location", "Location"),
    group("Overview", "Scale of Analysis", "o_scale", c(scale, "Boundary")),
    group("Overview", "Biodiversity data", "o_bio", c(
      "Observation type", "Response data type"
    )),
    group("Overview", "Predictors", "o_predictors", "Predictor types"),
    group("Overview", "Hypotheses", "o_concept", "Hypotheses"),
    group("Overview", "Assumptions", "o_assumptions", "Model assumptions"),
    group("Overview", "Algorithms", "o_algorithms", c(
      "Modelling techniques", "Model complexity", "Model averaging"
    )),
    group("Overview", "Workflow", "o_workflow", "Model workflow"),
    group("Overview", "Software", "o_software", c(
      "Software", "Code availability", "Data availability"
    )),
    group("Data", "Biodiversity data", "d_bio", c(
      "Taxon names", "Taxonomic reference system", "Ecological level",
      "Data sources", "Sampling design", "Sample size", "Clipping",
      "Scaling", "Cleaning", "Absence data", "Background data",
      "Errors and biases"
    )),
    group("Data", "Data partitioning", "d_part", c(
      "Training data", "Validation data", "Test data"
    )),
    group("Data", "Predictor variables", "d_pred", c(
      "Predictor variables", "Data sources", scale[1:2],
      "Coordinate reference system", scale[3:4], "Data processing",
      "Errors and biases", "Dimension reduction"
    )),
    group("Data", "Transfer data", "d_proj", c(
      "Data sources", scale, "Models and scenarios", "Data processing",
      "Quantification of Novelty"
    )),
    group(
      "Model", "Variable pre-selection", "m_preselect",
      "Variable pre-selection"
    ),
    group("Model", "Multicollinearity", "m_multicol", "Multicollinearity"),
    group("Model", "Model settings", "m_settings", c(
      "Model settings (fitting)", "Model settings (extrapolation)"
    )),
    group("Model", "Model estimates", "m_estim", c(
      "Coefficients", "Parameter uncertainty", "Variable importance"
    )),
    group(
      "Model", "Model selection - model averaging - ensembles",
      "m_selection", c("Model selection", "Model averaging", "Model ensembles")
    ),
    group(
      "Model", "Analysis and Correction of non-independence", "m_depend",
      c("Spatial autocorrelation", "Temporal autocorrelation", "Nested data")
    ),
    group(
      "Model", "Threshold selection", "m_threshold", "Threshold selection"
    ),
    group("Assessment", "Performance statistics", "a_perform", c(
      "Performance on training data", "Performance on validation data",
      "Performance on test data"
    )),
    group("Assessment", "Plausibility check", "a_plausibility", c(
      "Response shapes", "Expert judgement"
    )),
    group("Prediction", "Prediction output", "p_output", c(
      "Prediction unit", "Post-processing"
    )),
    group("Prediction", "Uncertainty quantification", "p_uncertainty", c(
      "Algorithmic uncertainty", "Input data uncertainty",
      "Parameter uncertainty", "Scenario uncertainty", "Novel environments"
    ))
  )
}

# Text for every fit, once when it is the same for all of them.
odmap_by_model <- function(fits, text) {
  values <- vapply(fits, text, "")
  if (length(unique(values)) == 1L) {
    return(values[[1]])
  }
  labels <- sdm_method_label(vapply(fits, `[[`, "", "method"))
  paste0(labels, ": ", values, collapse = "; ")
}

odmap_extent <- function(r) {
  e <- if (nzchar(terra::crs(r))) lonlat_extent(r) else as.vector(terra::ext(r))
  paste(
    paste(format(round(e, 4), trim = TRUE, drop0trailing = TRUE),
      collapse = ", "
    ),
    "(xmin, xmax, ymin, ymax)"
  )
}

odmap_resolution <- function(r) {
  res <- paste(signif(terra::res(r), 4), collapse = " x ")
  lonlat <- terra::is.lonlat(r, perhaps = TRUE, warn = FALSE)
  if (isTRUE(lonlat)) {
    paste(res, "degrees")
  } else {
    unit <- terra::linearUnits(r)
    if (isTRUE(unit == 1)) paste(res, "metres") else paste(res, "map units")
  }
}

odmap_crs <- function(r) {
  d <- terra::crs(r, describe = TRUE)
  if (is.na(d$name)) {
    return("")
  }
  code <- if (!is.na(d$code)) sprintf(" (%s:%s)", d$authority, d$code)
  paste0(d$name, code)
}

odmap_overview <- function(fits, ensemble) {
  r <- fits[[1]]$prediction
  species <- unique(vapply(fits, `[[`, "", "species"))
  species <- paste(gsub(".", " ", species, fixed = TRUE), collapse = "; ")
  methods <- unique(vapply(fits, `[[`, "", "method"))
  packages <- sdmApp_methods()$package[match(methods, sdmApp_methods()$id)]
  packages <- setdiff(unique(c("sdmApp", "terra", "dismo", packages)), "stats")
  versions <- vapply(packages, function(p) {
    v <- tryCatch(as.character(utils::packageVersion(p)),
      error = function(e) NULL
    )
    paste(c(p, v), collapse = " ")
  }, "")
  list(
    o_objective_2 = paste(
      "Continuous suitability maps and presence/absence maps"
    ),
    o_taxon_1 = species,
    d_bio_1 = species,
    o_scale_1 = odmap_extent(r),
    o_scale_2 = odmap_resolution(r),
    o_algorithms_1 = paste(sdm_method_label(methods), collapse = "; "),
    o_algorithms_3 = if (is.null(ensemble)) {
      if (length(fits) == 1L) "No model averaging (single model)" else ""
    } else {
      "Weighted average of the models (see Model averaging)"
    },
    o_software_1 = paste0(
      R.version.string, ", with the packages ",
      paste(versions, collapse = ", ")
    )
  )
}

odmap_data <- function(fits, projection) {
  out <- list(
    d_bio_6 = odmap_by_model(fits, function(f) {
      n <- nrow(f$data)
      presences <- sum(f$data$pa == 1)
      sprintf(
        "%d points: %d presences and %d absences or background points (prevalence %.2f)", # nolint: line_length_linter.
        n, presences, n - presences, presences / n
      )
    }),
    d_part_1 = paste(
      "Final models fitted on all points; in cross-validation, on the points",
      "outside the left-out fold"
    ),
    d_part_2 = odmap_by_model(fits, function(f) {
      sprintf("%d-fold cross-validation, %s", f$settings$k, if (
        isTRUE(f$settings$spatial)
      ) {
        "with folds defined beforehand (for example spatial blocks)"
      } else {
        "with random folds"
      })
    }),
    d_pred_1 = odmap_by_model(fits, function(f) {
      paste(f$predictors, collapse = ", ")
    }),
    d_pred_5 = odmap_crs(fits[[1]]$prediction)
  )
  if (!is.null(projection)) {
    out <- c(out, list(
      d_proj_2 = odmap_extent(projection$prediction),
      d_proj_3 = odmap_resolution(projection$prediction),
      d_proj_8 = paste(
        "Multivariate environmental similarity surface (MESS), on the",
        "predictors and fitting data of each model"
      )
    ))
  }
  out
}

odmap_model <- function(fits, ensemble) {
  settings <- vapply(fits, function(f) {
    params <- default_params(f$method)
    params[names(f$settings$params)] <- f$settings$params
    values <- vapply(params, function(p) {
      if (is.null(p)) "chosen from the data" else format(p)
    }, "")
    paste0(f$method, ": ", if (length(values) == 0L) {
      "no settings"
    } else {
      paste0(names(params), " (", values, ")", collapse = ", ")
    })
  }, "")
  out <- list(
    m_settings_1 = paste(settings, collapse = "; "),
    m_threshold_1 = paste0(
      "Threshold maximising the true skill statistic of the pooled ",
      "out-of-fold predictions: ",
      if (is.null(ensemble)) {
        odmap_by_model(fits, function(f) format(signif(f$threshold, 3)))
      } else {
        format(signif(ensemble$threshold, 3))
      }
    )
  )
  if (!is.null(ensemble)) {
    s <- ensemble$settings
    w <- ensemble$weights
    out$m_selection_2 <- paste0(
      switch(s$weight,
        auc = "Weights proportional to the mean cross-validated AUC",
        tss = paste(
          "Weights proportional to the mean cross-validated true skill",
          "statistic"
        ),
        equal = "Equal weights"
      ),
      ", leaving out models with a mean AUC below ", s$min_auc, ": ",
      paste0(w$Model, " ", sprintf("%.3f", w$Weight), collapse = ", ")
    )
    out$m_selection_3 <- paste(
      "Ensemble of modelling methods, each suitability map rescaled to",
      "[0, 1]"
    )
  }
  out
}

odmap_results <- function(fits, ensemble, projection) {
  metric <- function(x) {
    x <- x[!is.na(x)]
    if (length(x) == 0L) {
      return("not available")
    }
    if (length(x) == 1L) {
      return(sprintf("%.3f", x))
    }
    sprintf("%.3f (SD %.3f)", mean(x), stats::sd(x))
  }
  performance <- odmap_by_model(fits, function(f) {
    m <- f$fold_metrics
    sprintf(
      "AUC %s, TSS %s, Boyce index %s", metric(m$auc), metric(m$tss),
      metric(m$boyce)
    )
  })
  if (!is.null(ensemble)) {
    m <- ensemble$metrics
    performance <- paste0(
      performance, "; Ensemble (pooled out-of-fold predictions): ",
      paste(m$Metric, sprintf("%.3f", m$Value), collapse = ", ")
    )
  }
  out <- list(
    a_perform_2 = paste("Mean across folds.", performance),
    p_output_1 = if (is.null(ensemble)) {
      paste(
        "Suitability on the scale of each method, and presence/absence"
      )
    } else {
      "Suitability rescaled to [0, 1] and averaged, and presence/absence"
    }
  )
  if (!is.null(ensemble)) {
    out$p_uncertainty_1 <- paste(
      "Weighted standard deviation across models, and share of the models",
      "predicting presence"
    )
  }
  with_sd <- vapply(fits, function(f) !is.null(f$uncertainty), logical(1))
  if (all(with_sd)) {
    out$p_uncertainty_3 <- paste(
      "Standard deviation of the predictions across the models fitted in",
      "cross-validation"
    )
  }
  if (!is.null(projection)) {
    out$p_uncertainty_5 <- sprintf(
      "MESS map: %.1f%% of the projected area has novel conditions (MESS < 0)",
      projection$novel_percent
    )
  }
  out
}
