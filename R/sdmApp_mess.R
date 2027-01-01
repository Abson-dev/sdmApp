#' Multivariate environmental similarity surface (MESS)
#'
#' Measures how similar the environment of each cell is to the conditions
#' used to fit a model (Elith et al. 2010). Negative values flag cells where
#' at least one predictor is outside the range of the reference data, so that
#' predictions there are extrapolations and should be interpreted with care.
#' This is essential when projecting a model to future climates or to a new
#' region.
#'
#' For each predictor, the similarity of a cell with value \eqn{p} is computed
#' from \eqn{f}, the percentage of reference values not larger than \eqn{p}:
#' \eqn{100 (p - min) / (max - min)} if \eqn{f = 0}, \eqn{2f} if
#' \eqn{0 < f \le 50}, \eqn{2 (100 - f)} if \eqn{50 \le f < 100} and
#' \eqn{100 (max - p) / (max - min)} if \eqn{f = 100}. The MESS is the
#' minimum similarity across predictors. The result is the same as
#' `dismo::mess()`, except that cells where a predictor is missing are `NA`
#' (dismo then uses the remaining predictors).
#'
#' For a categorical predictor (a factor in `env` or in `reference`), the
#' similarity is 100 for the categories found in the reference data and -100
#' for the others, which are novel conditions.
#'
#' @param env A [terra::SpatRaster-class] (or [raster::Raster-class]) of
#'   predictors where similarity is assessed (for example future climate).
#' @param reference A data frame or matrix of reference predictor values
#'   (for example the values at the occurrence points used to fit the model),
#'   with column names matching the layer names of `env`.
#' @param full Logical. If `TRUE`, also return the similarity of each
#'   predictor, as extra layers.
#'
#' @return A [terra::SpatRaster-class] with a `mess` layer (and one layer
#'   per predictor if `full = TRUE`).
#'
#' @references Elith, J., Kearney, M. and Phillips, S. (2010). The art of
#'   modelling range-shifting species. *Methods in Ecology and Evolution*,
#'   1(4), 330--342. \doi{10.1111/j.2041-210X.2010.00036.x}
#'
#' @export
#'
#' @examples
#' env <- terra::rast(system.file("extdata", c("bio1.tif", "bio12.tif"),
#'   package = "sdmApp"
#' ))
#' # Reference conditions: a subset of the cells.
#' set.seed(1)
#' reference <- terra::spatSample(env, 200, na.rm = TRUE, as.df = TRUE)
#' m <- sdmApp_mess(env, reference)
#' terra::plot(m)
sdmApp_mess <- function(env, reference, full = FALSE) {
  if (inherits(env, "Raster")) {
    env <- terra::rast(env)
  }
  if (!inherits(env, "SpatRaster")) {
    stop("'env' must be a SpatRaster or Raster* object.", call. = FALSE)
  }
  reference <- as.data.frame(reference)
  missing <- setdiff(names(env), names(reference))
  if (length(missing) > 0L) {
    stop("'reference' has no column for layer(s): ",
      paste(missing, collapse = ", "), ".",
      call. = FALSE
    )
  }

  similarity <- lapply(names(env), function(v) {
    if (terra::is.factor(env[[v]]) || is.factor(reference[[v]])) {
      return(category_similarity(env[[v]], reference[[v]]))
    }
    ref <- sort(reference[[v]][is.finite(reference[[v]])])
    if (length(ref) == 0L) {
      stop("No finite reference values for '", v, "'.", call. = FALSE)
    }
    lo <- ref[1]
    hi <- ref[length(ref)]
    range <- hi - lo
    terra::app(env[[v]], function(p) {
      f <- 100 * findInterval(p, ref) / length(ref)
      out <- ifelse(f == 0, 100 * (p - lo) / range,
        ifelse(f <= 50, 2 * f,
          ifelse(f < 100, 2 * (100 - f), 100 * (hi - p) / range)
        )
      )
      # Constant reference data: its value is at the edge of their range.
      if (range == 0) out[p == lo] <- 0
      out[is.na(p)] <- NA
      out
    })
  })
  similarity <- terra::rast(similarity)
  names(similarity) <- names(env)
  mess <- min(similarity)
  names(mess) <- "mess"
  if (full) c(mess, similarity) else mess
}

# Similarity of a categorical layer: 100 for the categories of `reference`,
# given by label or by code, and -100 for the others.
category_similarity <- function(layer, reference) {
  categories <- layer_categories(layer)
  found <- categories$label %in% as.character(reference)
  if (is.numeric(reference)) {
    found <- found | categories$id %in% reference
  }
  terra::classify(categories$codes,
    cbind(categories$id, ifelse(found, 100, -100)),
    others = NA
  )
}
