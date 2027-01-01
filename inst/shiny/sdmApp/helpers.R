# Pure helper functions used by the sdmApp shiny interface.
#
# Everything here works on terra (SpatRaster) and sf objects and has no
# dependency on shiny, so it can be unit tested from tests/testthat.

# The tidy-evaluation pronoun used inside ggplot2::aes(). Binding it here
# lets static checkers see it; aes() still treats the bare `.data` symbol as
# the pronoun.
.data <- ggplot2::.data

# Functions of the package used by the interface -----------------------------

# Bounding box of a raster in longitude/latitude (internal to the package).
lonlat_extent <- utils::getFromNamespace("lonlat_extent", "sdmApp")

# Rescaling of a model's map to [0, 1] (internal to the package).
rescale_to_map <- utils::getFromNamespace("rescale_to_map", "sdmApp")

sdm_method_label <- function(method) {
  m <- sdmApp::sdmApp_methods()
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

# Number of CPU cores for `n_tasks` independent model fits. Starting the
# parallel workers takes a few seconds, which only pays off for slow
# methods with several tasks; fast methods use one core. The number of
# cores is set by options(sdmApp.cores = ...), by default one less than
# the machine has, at most 4.
app_cores <- function(method, n_tasks) {
  fast <- c("glm", "bioclim", "domain", "mahal")
  if (method %in% fast || n_tasks < 4) {
    return(1L)
  }
  default <- max(1L, min(4L, parallel::detectCores() - 1L), na.rm = TRUE)
  as.integer(getOption("sdmApp.cores", default))
}

# Folder where climate layers are downloaded: the temporary folder of the
# session, unless the user chose one with options(sdmApp.download_dir = ...).
download_dir <- function() {
  getOption("sdmApp.download_dir", tempdir())
}

# Example data ---------------------------------------------------------------

example_layers <- function() {
  c("bio1.tif", "bio4.tif", "bio12.tif", "bio15.tif", "Elev.tif")
}

# A sample keeps the example fast: all 9,258 points make some methods slow.
example_points <- function() 1500L

# The example data set: predictors and a reproducible sample of the
# Niakhar occurrences (the R-Code tab writes the same steps).
example_data <- function() {
  env <- sdmApp::sdmApp_read_layers(
    system.file("extdata", example_layers(), package = "sdmApp")
  )
  occ <- utils::read.csv2(
    system.file("extdata", "Niakhar.csv", package = "sdmApp")
  )
  set.seed(1)
  occ <- occ[sort(sample(nrow(occ), example_points())), , drop = FALSE]
  list(env = env, occurrences = occ)
}

# Spatial thinning of the presences of an occurrence table (absences and
# rows without coordinates are kept), with sdmApp::sdmApp_thin(). Returns
# the kept rows; the attribute "thinned" gives the number removed.
thin_occurrences <- function(df, lon, lat, species, crs, distance) {
  pts <- sdmApp::sdmApp_occurrences(df, lon, lat, species, crs)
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

# Pearson correlation between layers, computed over all raster cells.
# Categorical layers have no correlation: they are left out.
continuous_layers <- function(env) {
  env[[which(!terra::is.factor(env))]]
}

correlation_matrix <- function(env) {
  layers <- continuous_layers(env)
  terra::layerCor(layers, "cor", use = "complete.obs")$correlation
}

correlation_pvalues <- function(env, occ, species) {
  vals <- terra::extract(continuous_layers(env), terra::vect(occ), ID = FALSE)
  ggcorrplot::cor_pmat(vals[stats::complete.cases(vals), , drop = FALSE])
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

# Projection ------------------------------------------------------------------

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
    "Novel conditions (MESS)" = "mess",
    "Uncertainty (SD)" = "uncertainty",
    "Agreement between models" = "agreement"
  )
  choices[choices %in% names(projection)]
}

plot_projection <- function(projection, which) {
  switch(which,
    prediction = sdmApp::sdmApp_RasterPlot(projection$prediction),
    presence_absence = sdmApp::sdmApp_PA(projection$presence_absence),
    change = plot_change(projection$change),
    range_change = plot_range_change(projection$range_change),
    mess = plot_mess(projection$mess),
    plot_layer(projection[[which]])
  )
}

# Data access -----------------------------------------------------------------

# Interpreting a fitted model ------------------------------------------------

plot_response_curves <- function(fit, type = "marginal") {
  curves <- sdmApp::sdmApp_response(fit, type = type)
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

plot_variable_importance <- function(fit,
                                     imp = sdmApp::sdmApp_importance(fit)) {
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

# Null distributions of the metrics, with the model's value as a line.
plot_null <- function(x) {
  labels <- c(auc = "AUC", tss = "TSS", boyce = "Boyce index")
  null <- utils::stack(x$null)
  null <- null[is.finite(null$values), ]
  null$metric <- factor(labels[as.character(null$ind)], labels)
  obs <- x$summary
  obs$metric <- factor(labels[obs$metric], labels)
  ggplot2::ggplot(null, ggplot2::aes(x = .data[["values"]])) +
    ggplot2::geom_histogram(bins = 20, fill = "grey70", colour = "white") +
    ggplot2::geom_vline(
      data = obs, ggplot2::aes(xintercept = .data[["observed"]]),
      colour = "#d7301f", linewidth = 1
    ) +
    ggplot2::facet_wrap(~metric, scales = "free") +
    ggplot2::labs(
      x = "Mean cross-validated value (red: the model)",
      y = "Null models"
    ) +
    ggplot2::theme_bw()
}

# Box plots of the fold metrics of several models.
plot_fold_metrics <- function(fits) {
  rows <- lapply(fits, function(f) {
    m <- f$fold_metrics
    data.frame(
      model = sdm_method_label(f$method),
      metric = rep(c("AUC", "TSS", "Boyce index"), each = nrow(m)),
      value = c(m$auc, m$tss, m$boyce)
    )
  })
  d <- do.call(rbind, rows)
  d <- d[is.finite(d$value), ]
  d$metric <- factor(d$metric, c("AUC", "TSS", "Boyce index"))
  ggplot2::ggplot(d, ggplot2::aes(
    x = .data[["model"]], y = .data[["value"]]
  )) +
    ggplot2::geom_boxplot(fill = "grey90", outlier.shape = NA) +
    ggplot2::geom_point(colour = "darkgreen", alpha = 0.7) +
    ggplot2::facet_wrap(~metric, scales = "free_y") +
    ggplot2::labs(x = NULL, y = NULL) +
    ggplot2::theme_bw() +
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 30, hjust = 1))
}

# Suitability maps of several models, each rescaled to [0, 1] so that
# models on different scales can be compared.
plot_model_maps <- function(fits) {
  rows <- lapply(fits, function(f) {
    r <- rescale_to_map(f$prediction, f)
    d <- raster_df(r, "value")
    d$model <- sdm_method_label(f$method)
    d
  })
  d <- do.call(rbind, rows)
  ggplot2::ggplot(d) +
    ggplot2::geom_raster(ggplot2::aes(
      x = .data[["x"]], y = .data[["y"]], fill = .data[["value"]]
    )) +
    ggplot2::scale_fill_viridis_c(name = "Suitability", limits = c(0, 1)) +
    ggplot2::scale_x_continuous(n.breaks = 3) +
    ggplot2::facet_wrap(~model) +
    ggplot2::coord_equal() +
    ggplot2::labs(x = NULL, y = NULL) +
    ggplot2::theme_bw() +
    ggplot2::theme(panel.spacing.x = grid::unit(1.5, "lines"))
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
  r <- sdm_map_raster(fit, which)
  if (which == "presence_absence") sdmApp::sdmApp_PA(r) else plot_layer(r)
}

# A continuous map titled with the layer name.
plot_layer <- function(r) {
  sdmApp::sdmApp_RasterPlot(r) + ggplot2::ggtitle(names(r))
}

sdm_map_raster <- function(fit, which = "probability") {
  r <- switch(which,
    probability = fit$prediction,
    fit[[which]]
  )
  if (is.null(r)) {
    stop("This map is not available for this model.", call. = FALSE)
  }
  r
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

# R script of an analysis ----------------------------------------------------

# Code written as is (an R expression) rather than as a literal value.
r_code <- function(x) structure(x, class = "r_code")

# R literal for a value: code as is, strings quoted, numbers with 15
# significant digits; vectors of several values wrapped in c().
r_value <- function(x) {
  if (inherits(x, "r_code")) {
    return(unclass(x))
  }
  if (is.integer(x)) {
    x <- as.numeric(x)
  }
  out <- vapply(x, deparse, "", USE.NAMES = FALSE)
  if (length(x) == 1L) out else paste0("c(", paste(out, collapse = ", "), ")")
}

# A function call; when it is longer than a line, its arguments fill
# indented lines of up to 80 characters. Unnamed arguments are passed by
# position.
r_call <- function(fun, args, assign = NULL) {
  values <- vapply(args, r_value, "")
  arg_names <- names(args)
  if (is.null(arg_names)) {
    arg_names <- rep("", length(args))
  }
  parts <- ifelse(nzchar(arg_names), paste(arg_names, "=", values), values)
  start <- if (is.null(assign)) "" else paste(assign, "<- ")
  one_line <- paste0(start, fun, "(", paste(parts, collapse = ", "), ")")
  if (nchar(one_line) <= 80 && !grepl("\n", one_line, fixed = TRUE)) {
    return(one_line)
  }
  parts <- paste0(parts, c(rep(",", length(parts) - 1L), ""))
  lines <- character()
  current <- ""
  for (part in parts) {
    candidate <- if (nzchar(current)) paste(current, part) else part
    too_long <- nchar(candidate) > 78 || grepl("\n", part, fixed = TRUE)
    if (nzchar(current) && too_long) {
      lines <- c(lines, current)
      current <- part
    } else {
      current <- candidate
    }
  }
  lines <- c(lines, current)
  paste0(start, fun, "(\n  ", paste(lines, collapse = "\n  "), "\n)")
}

# File paths with forward slashes (valid in R on every system).
r_path <- function(path) normalizePath(path, winslash = "/", mustWork = FALSE)

# Several file paths, one per line.
r_paths <- function(paths) {
  quoted <- vapply(r_path(paths), deparse, "", USE.NAMES = FALSE)
  r_code(paste0("c(\n    ", paste(quoted, collapse = ",\n    "), "\n  )"))
}

r_section <- function(title) {
  c("", paste("#", title, strrep("-", max(3, 76 - nchar(title)))), "")
}

# The R script reproducing an analysis done in the interface. `steps` is a
# list describing what was done (built in controllers/ui_code.R); missing
# elements are steps not done. Every step is written with the exported
# functions of sdmApp, with the settings and seeds of the interface, so
# that the script gives the same results.
analysis_script <- function(steps) {
  species <- steps$occ$species
  c(
    paste0("# Created with sdmApp ", steps$version, " on ", steps$date, "."),
    "# Rerun it to reproduce the analysis done in the interface.",
    "",
    "library(sdmApp)",
    script_env(steps$env),
    script_occ(steps$occ, steps$thin),
    script_future(steps$future),
    script_collinearity(
      steps$correlation, steps$vif, length(steps$env$categorical) > 0
    ),
    if (isTRUE(steps$enfa)) {
      c(
        r_section("Ecological-niche factor analysis"),
        sprintf(
          "enfa <- sdmApp_enfa(env, occ[occ[[%s]] == 1, ])", r_value(species)
        ),
        "enfa",
        "sdmApp_enfa_plot(enfa, n = terra::nlyr(env))"
      )
    },
    if (!is.null(steps$autocor)) {
      c(
        r_section("Spatial autocorrelation"),
        "set.seed(1994)",
        r_call("blockCV::cv_spatial_autocor", list(
          r = r_code(paste0("env[[", r_value(steps$autocor), "]]")),
          plot = r_code("FALSE"), progress = r_code("FALSE")
        ), assign = "autocor"),
        "autocor$range"
      )
    },
    script_blocks(steps$blocks, species),
    script_models(steps$models, species, has_blocks = !is.null(steps$blocks)),
    script_compare(steps$models, steps$compare),
    script_ensemble(steps$ensemble),
    if (!is.null(steps$future)) script_projections(steps$projections)
  )
}

# The download folder in the script: tempdir() as code, since its value
# changes with every session.
script_download_dir <- function() {
  dir <- getOption("sdmApp.download_dir")
  if (is.null(dir)) r_code("tempdir()") else r_path(dir)
}

script_download_note <- function() {
  if (is.null(getOption("sdmApp.download_dir"))) {
    "# Replace tempdir() with a folder of yours to keep the downloads."
  }
}

script_env <- function(env) {
  if (is.null(env)) {
    return(NULL)
  }
  c(
    r_section("Environmental variables"),
    if (identical(env$type, "example")) {
      c(
        "# The example data shipped with sdmApp.",
        r_call("sdmApp_read_layers", list(r_code(paste0(
          "system.file(\"extdata\", ", r_value(env$layers),
          ", package = \"sdmApp\")"
        ))), assign = "env")
      )
    } else if (identical(env$type, "worldclim")) {
      c(
        "# WorldClim 2.1 bioclimatic variables.",
        script_download_note(),
        r_call("sdmApp_worldclim",
          list(
            extent = env$extent, res = env$res, path = script_download_dir()
          ),
          assign = "env"
        )
      )
    } else {
      args <- list(r_paths(env$paths))
      if (length(env$categorical)) {
        args$categorical <- env$categorical
      }
      r_call("sdmApp_read_layers", args, assign = "env")
    }
  )
}

script_occ <- function(occ, thin) {
  if (is.null(occ)) {
    return(NULL)
  }
  read <- if (identical(occ$type, "gbif")) {
    c(
      "# Presences from GBIF, plus random background points (absences).",
      r_call("sdmApp_gbif", list(
        occ$gbif_species,
        extent = occ$extent, limit = occ$limit
      ), assign = "presence"),
      "presence <- terra::vect(presence,",
      "  geom = c(\"lon\", \"lat\"), crs = \"EPSG:4326\"",
      ")",
      "presence <- terra::crds(terra::project(presence, terra::crs(env)))",
      r_call("sdmApp_background", c(
        list(
          r_code("presence"), r_code("env"),
          n = occ$background, species = occ$gbif_species
        ),
        if (!is.null(occ$buffer)) list(buffer = occ$buffer)
      ), assign = "occ_table")
    )
  } else if (identical(occ$type, "example")) {
    c(
      "# The example occurrences shipped with sdmApp, a random sample.",
      paste0(
        "occ_table <- utils::read.csv2(system.file(\"extdata\", ",
        "\"Niakhar.csv\", package = \"sdmApp\"))"
      ),
      "set.seed(1)",
      paste0(
        "occ_table <- occ_table[sort(sample(nrow(occ_table), ",
        r_value(occ$n), ")), ]"
      )
    )
  } else if (is.null(occ$path)) {
    "# occ_table: the occurrence table used in the interface."
  } else {
    file_type <- if (is.null(occ$file_type)) {
      occurrence_type(occ$path)
    } else {
      occ$file_type
    }
    path <- r_path(occ$path)
    switch(file_type,
      text = r_call("read.table", list(
        path,
        header = r_code("TRUE"),
        sep = if (is.null(occ$sep)) ";" else occ$sep,
        dec = if (is.null(occ$dec)) "," else occ$dec
      ), assign = "occ_table"),
      Excel = r_call("readxl::read_excel", list(
        path,
        .name_repair = "universal_quiet"
      ), assign = "occ_table"),
      SPSS = r_call("haven::read_sav", list(path), assign = "occ_table"),
      Stata = r_call("haven::read_dta", list(path), assign = "occ_table"),
      SAS = r_call("haven::read_sas", list(path), assign = "occ_table")
    )
  }
  thinning <- unlist(lapply(thin, function(d) {
    c(
      "# Spatial thinning of the presences.",
      r_call("sdmApp_thin", list(
        r_code("occ"),
        distance = d, column = occ$species
      ), assign = "occ")
    )
  }))
  c(
    r_section("Species occurrences"),
    read,
    r_call("sdmApp_occurrences", list(
      r_code("as.data.frame(occ_table)"), occ$lon, occ$lat, occ$species,
      crs = r_code("terra::crs(env)")
    ), assign = "occ"),
    thinning
  )
}

script_future <- function(future) {
  if (is.null(future)) {
    return(NULL)
  }
  c(
    r_section("Projection layers"),
    if (identical(future$type, "cmip6")) {
      c(
        "# CMIP6 bioclimatic variables.",
        script_download_note(),
        r_call("sdmApp_cmip6", list(
          extent = future$extent, model = future$model, ssp = future$ssp,
          time = future$time, res = future$res,
          path = script_download_dir(), template = r_code("env")
        ), assign = "future")
      )
    } else {
      args <- list(r_paths(future$paths))
      if (length(future$categorical)) {
        args$categorical <- future$categorical
      }
      r_call("sdmApp_read_layers", args, assign = "future")
    }
  )
}

script_collinearity <- function(correlation, vif, categorical = FALSE) {
  if (!isTRUE(correlation) && is.null(vif)) {
    return(NULL)
  }
  c(
    r_section("Collinearity between predictors"),
    if (isTRUE(correlation)) {
      paste0(
        "terra::layerCor(",
        if (categorical) "env[[which(!terra::is.factor(env))]]" else "env",
        ", \"cor\", use = \"complete.obs\")$correlation"
      )
    },
    if (!is.null(vif)) {
      r_call("sdmApp_vif", list(r_code("env"), threshold = vif))
    }
  )
}

script_blocks <- function(blocks, species) {
  if (is.null(blocks)) {
    return(NULL)
  }
  if (identical(blocks$type, "cluster")) {
    return(c(
      r_section("Environmental clusters for cross-validation"),
      r_call("sdmApp_cluster_folds", list(
        r_code("occ"), r_code("env"), species,
        k = blocks$k
      ), assign = "blocks")
    ))
  }
  c(
    r_section("Spatial blocks for cross-validation"),
    "set.seed(1994)",
    r_call("blockCV::cv_spatial", list(
      x = r_code("occ"), column = species, r = r_code("env"),
      size = blocks$size, k = blocks$k, selection = blocks$selection,
      iteration = 100, biomod2 = r_code("FALSE"), plot = r_code("FALSE"),
      progress = r_code("FALSE"), report = r_code("FALSE")
    ), assign = "blocks")
  )
}

script_models <- function(models, species, has_blocks) {
  if (length(models) == 0L) {
    return(NULL)
  }
  fits <- lapply(models, function(m) {
    spatial <- isTRUE(m$spatial) && has_blocks
    folds <- if (spatial) {
      list(fold_ids = r_code("blocks$folds_ids"))
    } else {
      list(k = m$k)
    }
    name <- paste0("fit_", m$method)
    data <- r_code(paste0("env[[", r_value(m$predictors), "]]"))
    tune <- NULL
    params <- list()
    if (!is.null(m$tuning)) {
      tuning <- paste0("tuning_", m$method)
      tune <- c(
        r_call("sdmApp_tune", c(
          list(data, r_code("occ"), species, method = m$method),
          folds, list(metric = m$tuning$metric)
        ), assign = tuning),
        tuning
      )
      best <- paste0(tuning, "$best")
      if (isTRUE(m$params$balanced)) {
        best <- paste0("c(", best, ", list(balanced = TRUE))")
      }
      params <- list(params = r_code(best))
    } else if (length(m$params)) {
      values <- vapply(m$params, r_value, "")
      params <- list(params = r_code(paste0(
        "list(", paste(names(m$params), "=", values, collapse = ", "), ")"
      )))
    }
    c(
      paste("#", sdm_method_label(m$method)),
      if (isTRUE(m$stale)) {
        paste(
          "# (fitted before the occurrences last changed: refit it in the",
          "interface to get the same results)"
        )
      },
      if (isTRUE(m$spatial) && !has_blocks) {
        paste(
          "# (cross-validated on blocks that have since been",
          "reset: random folds here)"
        )
      },
      tune,
      r_call("sdmApp_fit", c(list(
        data, r_code("occ"), species,
        method = m$method
      ), folds, params), assign = name),
      name,
      paste0("sdmApp_importance(", name, ")"),
      if (!is.null(m$null_n)) {
        paste0("sdmApp_null(", name, ", n = ", r_value(m$null_n), ")")
      },
      paste0("terra::plot(", name, "$prediction)"),
      ""
    )
  })
  c(r_section("Models"), utils::head(unlist(fits), -1))
}

script_compare <- function(models, metric) {
  if (is.null(metric) || length(models) < 2L) {
    return(NULL)
  }
  fits <- paste0("fit_", vapply(models, `[[`, "", "method"))
  c(
    r_section("Comparison of models"),
    r_call("sdmApp_compare", list(
      r_code(paste0("list(", paste(fits, collapse = ", "), ")")),
      metric = metric
    ))
  )
}

script_ensemble <- function(ens) {
  if (is.null(ens)) {
    return(NULL)
  }
  c(
    r_section("Ensemble"),
    r_call("sdmApp_ensemble", list(
      r_code(paste0("list(", paste0("fit_", ens$models, collapse = ", "), ")")),
      weight = ens$weight, min_auc = ens$min_auc
    ), assign = "ensemble"),
    "ensemble",
    "sdmApp_importance(ensemble)",
    "terra::plot(ensemble$prediction)"
  )
}

script_projections <- function(projections) {
  if (length(projections) == 0L) {
    return(NULL)
  }
  out <- lapply(projections, function(p) {
    model <- if (p == "ensemble") "ensemble" else paste0("fit_", p)
    name <- paste0("projection_", p)
    c(
      paste0(name, " <- sdmApp_project(", model, ", future)"),
      name,
      paste0("terra::plot(", name, "$prediction)"),
      ""
    )
  })
  c(r_section("Projections"), utils::head(unlist(out), -1))
}

# Elements of the ODMAP protocol (sdmApp::sdmApp_odmap()) known from the
# steps of the analysis: only what the interface did, nothing guessed.
odmap_info <- function(steps, projected = FALSE) {
  info <- list()
  occ <- steps$occ
  cleaning <- NULL
  if (identical(occ$type, "gbif")) {
    info$o_bio_2 <- "presence/background"
    info$d_bio_4 <- sprintf(
      paste(
        "Global Biodiversity Information Facility (https://www.gbif.org):",
        "georeferenced records of %s, up to %s records"
      ),
      occ$gbif_species, format(occ$limit)
    )
    cleaning <- paste(
      "Records with geospatial issues, without coordinates or at (0, 0)",
      "and duplicated coordinates removed"
    )
    info$d_bio_11 <- paste0(
      format(occ$background), " points requested, drawn at random from the ",
      "cells without presence",
      if (!is.null(occ$buffer)) {
        paste0(", within ", occ$buffer, " km of a presence")
      }
    )
  } else if (identical(occ$type, "example")) {
    info$d_bio_4 <- "Example data shipped with sdmApp (Ndao et al. 2019)"
  }
  if (length(steps$thin)) {
    cleaning <- c(cleaning, sprintf(
      "Presences thinned to at least %s km from each other",
      format(max(steps$thin))
    ))
  }
  info$d_bio_9 <- if (length(cleaning)) paste(cleaning, collapse = "; ")

  if (identical(steps$env$type, "worldclim")) {
    info$o_predictors_1 <- "climatic"
    info$d_pred_2 <- sprintf(
      paste(
        "WorldClim 2.1 bioclimatic variables (Fick and Hijmans 2017), at",
        "%s arc-minutes"
      ),
      format(steps$env$res)
    )
  } else if (identical(steps$env$type, "example")) {
    info$d_pred_2 <- "Example data shipped with sdmApp"
  }
  collinearity <- c(
    if (isTRUE(steps$correlation)) "pairwise correlations",
    if (!is.null(steps$vif)) {
      paste("variance inflation factors (threshold", paste0(steps$vif, ")"))
    }
  )
  if (length(collinearity)) {
    info$m_multicol_1 <- paste(
      "Examined with", paste(collinearity, collapse = " and ")
    )
  }

  blocks <- steps$blocks
  on_blocks <- vapply(steps$models, function(m) {
    isTRUE(m$spatial) && !isTRUE(m$stale)
  }, logical(1))
  if (!is.null(blocks) && length(on_blocks) && all(on_blocks)) {
    info$d_part_2 <- if (identical(blocks$type, "cluster")) {
      sprintf(
        paste(
          "%s-fold cross-validation on environmental clusters (k-means on",
          "the predictors)"
        ),
        blocks$k
      )
    } else {
      sprintf(
        "%s-fold cross-validation on spatial blocks of %s m (%s allocation)",
        blocks$k, format(blocks$size), blocks$selection
      )
    }
  }
  tuned <- Filter(function(m) !is.null(m$tuning), steps$models)
  if (length(tuned)) {
    info$m_selection_1 <- paste(
      "Settings chosen by cross-validation:",
      paste(vapply(tuned, function(m) {
        sprintf(
          "%s (best mean %s)", sdm_method_label(m$method),
          c(auc = "AUC", tss = "TSS", boyce = "Boyce index")[[
            m$tuning$metric
          ]]
        )
      }, ""), collapse = ", ")
    )
  }
  if (projected && identical(steps$future$type, "cmip6")) {
    info$d_proj_1 <- "CMIP6 projections downscaled by WorldClim 2.1"
    info$d_proj_4 <- steps$future$time
    info$d_proj_6 <- sprintf(
      "Climate model %s, shared socio-economic pathway SSP%s",
      steps$future$model, steps$future$ssp
    )
  }
  info
}

# HTML report of an analysis ------------------------------------------------

# The analysis script as a knitr::spin() report: its section comments
# become headings, and every result and map is shown below its code.
report_script <- function(steps) {
  code <- analysis_script(steps)
  # Drop the script's own header (two comment lines and a blank line).
  code <- code[-(1:3)]
  heading <- grepl("^# .* -{3,}$", code)
  code[heading] <- paste0(
    "#' ## ", sub(" -{3,}$", "", sub("^# ", "", code[heading]))
  )
  c(
    "#' # Species distribution modelling report",
    "#'",
    paste0(
      "#' Created with sdmApp ", steps$version, " on ", steps$date,
      ". This report reruns every step of the analysis done in the",
      " interface, with the same settings and seeds, and shows its results."
    ),
    "",
    "#+ setup, include = FALSE",
    paste0(
      "knitr::opts_chunk$set(error = TRUE, message = FALSE, ",
      "fig.width = 7, fig.height = 5, dpi = 96)"
    ),
    "",
    code
  )
}

# Run a spin() script and write it, with its results, as a single
# self-contained HTML file (no pandoc needed: plots and styles are
# embedded, and no file is fetched from the internet).
render_report <- function(script, file, title = "sdmApp report") {
  if (!requireNamespace("markdown", quietly = TRUE)) {
    stop("The report needs the 'markdown' package: ",
      "install.packages(\"markdown\")",
      call. = FALSE
    )
  }
  dir <- tempfile("sdmApp-report")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  old <- setwd(dir)
  on.exit(setwd(old), add = TRUE, after = FALSE)
  writeLines(script, "report.R")
  rmd <- knitr::spin("report.R", knit = FALSE, format = "Rmd")
  md <- knitr::knit(rmd,
    output = "report.md", quiet = TRUE,
    envir = new.env(parent = globalenv())
  )
  markdown::mark_html(md,
    output = file.path(dir, "report.html"),
    options = "+embed_resources-js_highlight-js_math+toc",
    meta = list(
      title = title, js = NULL,
      css = system.file("resources", "default.css", package = "markdown")
    )
  )
  file.copy(file.path(dir, "report.html"), file, overwrite = TRUE)
  invisible(file)
}
