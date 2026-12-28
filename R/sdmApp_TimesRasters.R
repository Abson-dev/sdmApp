#' Mask a probability-of-occurrence map with a presence/absence map
#'
#' Multiplies a probability-of-occurrence raster by a presence/absence
#' raster so that only cells predicted as presence keep their probability
#' value; absence cells become zero. The name of the first raster is
#' preserved on the result.
#'
#' @param x Probability-of-occurrence map, a [terra::SpatRaster-class]
#'   object.
#' @param y Presence/absence map, a [terra::SpatRaster-class] object with
#'   the same extent, resolution and coordinate reference system as `x`.
#'   Two [raster::RasterLayer-class] objects are also accepted.
#'
#' @return The probability of occurrence restricted to presence cells, an
#'   object of the same class as `x`.
#'
#' @author Aboubacar HEMA
#'
#' @export
#'
#' @examples
#' r <- terra::rast(system.file("extdata", "AETI.tif", package = "sdmApp"))
#' r2 <- r > terra::global(r, "mean", na.rm = TRUE)[[1]]
#' r <- r / terra::global(r, "max", na.rm = TRUE)[[1]]
#' names(r) <- "probability of occurrence"
#' z <- sdmApp_TimesRasters(r, r2)
#' sdmApp_RasterPlot(z)
sdmApp_TimesRasters <- function(x, y) {
  both_raster <- inherits(x, "Raster") && inherits(y, "Raster")
  both_terra  <- inherits(x, "SpatRaster") && inherits(y, "SpatRaster")
  if (!both_raster && !both_terra) {
    stop("'x' and 'y' must both be SpatRaster objects (or both Raster* ",
         "objects).", call. = FALSE)
  }
  if (both_raster && !requireNamespace("raster", quietly = TRUE)) {
    stop("Install the 'raster' package to use Raster* objects, or convert ",
         "them with terra::rast().", call. = FALSE)
  }
  grids <- if (both_raster) list(terra::rast(x), terra::rast(y)) else list(x, y)
  if (!terra::compareGeom(grids[[1]], grids[[2]], stopOnError = FALSE)) {
    stop("'x' and 'y' must have the same extent, resolution and ",
         "coordinate reference system.", call. = FALSE)
  }
  z <- x * y
  names(z) <- names(x)
  z
}
