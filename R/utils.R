# Internal helpers. Not exported.

# State of the random number generator (NULL when not used yet in the
# session), and its restoration. Functions that set a seed restore the
# user's state on exit, so that they do not affect later random numbers.
random_state <- function() {
  globalenv()[[".Random.seed"]]
}

restore_random_state <- function(state) {
  genv <- globalenv()
  if (!is.null(state)) {
    genv[[".Random.seed"]] <- state
  } else if (!is.null(genv[[".Random.seed"]])) {
    rm(list = ".Random.seed", envir = genv)
  }
  invisible()
}

# Is `x` a raster we know how to draw? Accepts raster's Raster* classes and
# terra's SpatRaster.
.is_raster <- function(x) {
  inherits(x, c("Raster", "SpatRaster"))
}

# Turn the first layer of a raster into a data frame with columns
# Easting, Northing and MAP, sampling at most `size` cells on a regular grid
# so that large rasters stay quick to plot.
.raster_to_df <- function(x, size = 5e5) {
  if (!inherits(x, "SpatRaster")) {
    x <- terra::rast(x)
  }
  x <- x[[1]]
  if (terra::is.factor(x)) {
    # Draw the codes of the categories.
    levels(x) <- NULL
  }
  if (terra::ncell(x) > size) {
    x <- terra::spatSample(x, size, method = "regular", as.raster = TRUE)
  }
  map_df <- terra::as.data.frame(x, xy = TRUE, na.rm = TRUE)
  colnames(map_df) <- c("Easting", "Northing", "MAP")
  map_df
}

# Categories of a layer: its codes (without categories), and the identifier
# and label of each category. A layer without categories gets one per value.
layer_categories <- function(layer) {
  if (!terra::is.factor(layer)) {
    layer <- terra::as.factor(layer)
  }
  categories <- terra::cats(layer)[[1]]
  label <- as.character(categories[[terra::activeCat(layer) + 1]])
  levels(layer) <- NULL
  list(codes = layer, id = categories[[1]], label = label)
}

# Name of the first layer, for plot titles.
.layer_name <- function(x) {
  names(x)[1]
}

.title_theme <- function() {
  ggplot2::theme(plot.title = ggplot2::element_text(hjust = 0.5, size = 10))
}
