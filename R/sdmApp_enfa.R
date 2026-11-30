#' Ecological-niche factor analysis (ENFA)
#'
#' Compares the environmental conditions where a species occurs with those
#' available in the whole study area, and summarises the difference along
#' one axis of *marginality* and several axes of *specialization* (Hirzel et
#' al. 2002). The computation follows the factorial formulation of Basille et
#' al. (2008), as implemented in the \pkg{CENFA} package (Rinnan and Lawler
#' 2019), and returns the same results on the same data.
#'
#' The environmental layers are standardised with the mean and standard
#' deviation of the whole raster (the *global*, or available, habitat), and
#' their covariance matrix \eqn{R_G} is computed. The *species* habitat is
#' made of the raster cells holding at least one presence. Its mean in the
#' standardised space is the marginality vector \eqn{m}, and its covariance
#' matrix is \eqn{R_S}. The specialization factors are the eigenvectors of
#' \eqn{W = R_S^{-1/2} R_G R_S^{-1/2}} after projection orthogonally to the
#' marginality, and the eigenvalues measure how much narrower the species
#' habitat is than the global habitat along each factor.
#'
#' @param env A [terra::SpatRaster-class] (or [raster::Raster-class])
#'   object with the environmental predictors, at least two layers.
#' @param presence Species presence locations: an `sf` point object, a
#'   [terra::SpatVector-class], a `Spatial*` object, or a two-column matrix
#'   or data frame of x/y coordinates in the coordinate reference system of
#'   `env`.
#'
#' @return An object of class `sdmApp_enfa`: a list with
#' \describe{
#'   \item{`marginality`}{Overall marginality: the norm of the marginality
#'     vector. Values above 1 indicate a habitat clearly different from the
#'     average conditions.}
#'   \item{`specialization`}{Overall specialization: the square root of the
#'     mean of the eigenvalues in `sf`. Values above 1 indicate a species
#'     restricted to a narrow range of conditions.}
#'   \item{`marginality_vector`}{Named vector: the species mean of each
#'     standardised predictor.}
#'   \item{`sf`}{Eigenvalues of the marginality (first) and specialization
#'     factors.}
#'   \item{`sf_prop`}{`sf` as proportions of their sum.}
#'   \item{`co`}{Matrix of coefficients: one row per predictor and one column
#'     per factor (`Marg`, `Spec1`, `Spec2`, ...).}
#'   \item{`n_significant`}{Number of significant factors, marginality
#'     included, according to the broken-stick rule applied to `sf` (see
#'     [sdmApp_broken_stick()]), as in \pkg{CENFA}.}
#'   \item{`species_cov`, `global_cov`}{Covariance matrices \eqn{R_S} and
#'     \eqn{R_G} of the standardised predictors.}
#'   \item{`species_scores`, `global_scores`}{Coordinates of the species and
#'     global cells on the factors, used by [sdmApp_enfa_plot()].}
#'   \item{`n_presence_cells`}{Number of cells forming the species
#'     habitat.}
#' }
#'
#' @references
#' Hirzel, A. H., Hausser, J., Chessel, D. and Perrin, N. (2002).
#' Ecological-niche factor analysis: how to compute habitat-suitability maps
#' without absence data? *Ecology*, 83(7), 2027--2036.
#'
#' Basille, M., Calenge, C., Marboutin, E., Andersen, R. and Gaillard, J.-M.
#' (2008). Assessing habitat selection using multivariate statistics: some
#' refinements of the ecological-niche factor analysis. *Ecological
#' Modelling*, 211(1), 233--240. \doi{10.1016/j.ecolmodel.2007.09.006}
#'
#' Rinnan, D. S. and Lawler, J. (2019). Climate-niche factor analysis: a
#' spatial approach to quantifying species vulnerability to climate change.
#' *Ecography*, 42(8), 1494--1503. \doi{10.1111/ecog.03937}
#'
#' @seealso [sdmApp_enfa_plot()] for the biplot, [sdmApp_broken_stick()].
#'
#' @author Aboubacar HEMA
#' @export
#'
#' @examples
#' env <- terra::rast(system.file("extdata", c(
#'   "bio1.tif", "bio12.tif",
#'   "Elev.tif"
#' ), package = "sdmApp"))
#' occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'   package = "sdmApp"
#' ))
#' presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
#'
#' enfa <- sdmApp_enfa(env, presence)
#' enfa
#' sdmApp_enfa_plot(enfa)
sdmApp_enfa <- function(env, presence) {
  if (inherits(env, "Raster")) {
    env <- terra::rast(env)
  }
  if (!inherits(env, "SpatRaster")) {
    stop("'env' must be a SpatRaster or Raster* object.", call. = FALSE)
  }
  p <- terra::nlyr(env)
  if (p < 2) {
    stop("'env' must have at least two layers.", call. = FALSE)
  }

  # Global (available) habitat, standardised.
  values <- terra::values(env, mat = TRUE)
  colnames(values) <- names(env)
  z <- scale(values)
  layer_sd <- attr(z, "scaled:scale")
  if (any(!is.finite(layer_sd) | layer_sd == 0)) {
    stop("Each layer of 'env' must vary over the study area.", call. = FALSE)
  }
  global_cov <- stats::cov(z, use = "pairwise.complete.obs")

  # Species habitat: the cells holding at least one presence.
  cells <- .presence_cells(env, presence)
  complete <- stats::complete.cases(z)
  cells <- cells[complete[cells]]
  if (length(cells) <= p) {
    stop("ENFA needs more presence cells (", length(cells), ") than ",
      "predictors (", p, ").",
      call. = FALSE
    )
  }
  s <- z[cells, , drop = FALSE]
  mar <- colMeans(s)
  centred <- sweep(s, 2, mar)
  species_cov <- crossprod(centred) / (nrow(s) - 1)

  # Factorial decomposition (Basille et al. 2008).
  eig_s <- eigen(species_cov, symmetric = TRUE)
  keep <- eig_s$values > 1e-9
  rs_inv_sqrt <- eig_s$vectors[, keep, drop = FALSE] %*%
    diag(eig_s$values[keep]^-0.5, nrow = sum(keep)) %*%
    t(eig_s$vectors[, keep, drop = FALSE])
  w <- rs_inv_sqrt %*% global_cov %*% rs_inv_sqrt
  y <- rs_inv_sqrt %*% mar
  y <- y / sqrt(sum(y^2))
  proj <- diag(p) - y %*% t(y)
  h <- proj %*% w %*% proj
  eig_h <- eigen(h, symmetric = TRUE)

  marg_eigen <- as.numeric(
    (t(mar) %*% global_cov %*% mar) / (t(mar) %*% species_cov %*% mar)
  )
  sf <- c(marg_eigen, eig_h$values[-p])
  u <- rs_inv_sqrt %*% eig_h$vectors[, -p, drop = FALSE]
  u <- sweep(u, 2, sqrt(colSums(u^2)), "/")
  co <- cbind(mar, u)

  factor_names <- c("Marg", paste0("Spec", seq_len(p - 1)))
  dimnames(co) <- list(names(env), factor_names)
  names(sf) <- factor_names
  names(mar) <- names(env)
  dimnames(species_cov) <- dimnames(global_cov)

  structure(
    list(
      marginality = sqrt(sum(mar^2)),
      specialization = sqrt(mean(sf)),
      marginality_vector = mar,
      sf = sf,
      sf_prop = abs(sf) / sum(abs(sf)),
      co = co,
      n_significant = sdmApp_broken_stick(sf),
      species_cov = species_cov,
      global_cov = global_cov,
      species_scores = s %*% co,
      global_scores = z[complete, , drop = FALSE] %*% co,
      n_presence_cells = length(cells)
    ),
    class = "sdmApp_enfa"
  )
}

#' @export
print.sdmApp_enfa <- function(x, digits = 3, ...) {
  cat("Ecological-niche factor analysis\n\n")
  cat("Presence cells:   ", x$n_presence_cells, "\n")
  cat("Marginality:      ", format(x$marginality, digits = digits), "\n")
  cat("Specialization:   ", format(x$specialization, digits = digits), "\n")
  cat(
    "Significant factors (broken stick):",
    x$n_significant, "\n\n"
  )
  cat("Coefficients:\n")
  print(round(x$co, digits))
  invisible(x)
}

#' Broken-stick rule
#'
#' Number of eigenvalues that explain more variance than expected if the
#' total variance were split at random (the broken-stick model, Jackson
#' 1993). Used by [sdmApp_enfa()] to count the significant factors.
#'
#' The \eqn{j}-th of \eqn{k} eigenvalues is retained when its share of the
#' total exceeds \eqn{\frac{1}{k}\sum_{i=j}^{k} 1/i}. By default every such
#' eigenvalue is counted, which is the convention of \pkg{CENFA}. With
#' `sequential = TRUE` counting stops at the first eigenvalue that fails the
#' test, as recommended by Jackson (1993); this is stricter and assumes the
#' eigenvalues are sorted in decreasing order.
#'
#' @param eigenvalues Numeric vector of eigenvalues.
#' @param sequential Logical. Count only the leading run of eigenvalues that
#'   pass the test?
#'
#' @return An integer: the number of eigenvalues retained.
#'
#' @references Jackson, D. A. (1993). Stopping rules in principal components
#'   analysis: a comparison of heuristical and statistical approaches.
#'   *Ecology*, 74(8), 2204--2214.
#'
#' @export
#'
#' @examples
#' sdmApp_broken_stick(c(5, 2, 1, 0.5))
#' # Equal eigenvalues: CENFA's convention retains the last two.
#' sdmApp_broken_stick(c(1, 1, 1, 1))
#' sdmApp_broken_stick(c(1, 1, 1, 1), sequential = TRUE)
sdmApp_broken_stick <- function(eigenvalues, sequential = FALSE) {
  if (!is.numeric(eigenvalues) || length(eigenvalues) == 0L) {
    stop("'eigenvalues' must be a non-empty numeric vector.", call. = FALSE)
  }
  k <- length(eigenvalues)
  expected <- vapply(seq_len(k), function(j) sum(1 / (j:k)) / k, numeric(1))
  passes <- eigenvalues / sum(eigenvalues) > expected
  if (sequential) {
    return(if (all(passes)) k else which(!passes)[1] - 1L)
  }
  sum(passes)
}

#' Plot an ecological-niche factor analysis
#'
#' Biplot of an ENFA: the global habitat (white) and the species habitat
#' (grey) on two factors, drawn as convex hulls, with the coefficients of the
#' predictors as arrows.
#'
#' @param x An object returned by [sdmApp_enfa()].
#' @param xax,yax Integer. Factors on the horizontal and vertical axes;
#'   1 is the marginality factor, 2 the first specialization factor, and so
#'   on.
#' @param p Proportion of cells kept when drawing the hulls: the most
#'   outlying `1 - p` cells are left out so that a few extreme cells do not
#'   dominate the picture. Use `1` to keep them all.
#' @param n Number of predictors, the ones with the longest arrows, to
#'   label.
#'
#' @return A [ggplot2::ggplot] object.
#'
#' @author Aboubacar HEMA
#' @export
#'
#' @examples
#' env <- terra::rast(system.file("extdata", c(
#'   "bio1.tif", "bio12.tif",
#'   "Elev.tif"
#' ), package = "sdmApp"))
#' occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'   package = "sdmApp"
#' ))
#' presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
#' sdmApp_enfa_plot(sdmApp_enfa(env, presence), yax = 3)
sdmApp_enfa_plot <- function(x, xax = 1, yax = 2, p = 0.99, n = 5) {
  if (!inherits(x, "sdmApp_enfa")) {
    stop("'x' must be the output of sdmApp_enfa().", call. = FALSE)
  }
  k <- ncol(x$co)
  if (!all(c(xax, yax) %in% seq_len(k)) || xax == yax) {
    stop("'xax' and 'yax' must be two different factors between 1 and ", k,
      ".",
      call. = FALSE
    )
  }
  if (!is.numeric(p) || p <= 0 || p > 1) {
    stop("'p' must be in (0, 1].", call. = FALSE)
  }
  axes <- colnames(x$co)[c(xax, yax)]

  hull <- function(scores, label) {
    xy <- scores[, c(xax, yax), drop = FALSE]
    xy <- .trim_outliers(xy, p)
    xy <- xy[grDevices::chull(xy), , drop = FALSE]
    data.frame(x = xy[, 1], y = xy[, 2], habitat = label)
  }
  hulls <- rbind(
    hull(x$global_scores, "Reference habitat"),
    hull(x$species_scores, "Species habitat")
  )
  hulls$habitat <- factor(hulls$habitat,
    levels = c("Reference habitat", "Species habitat")
  )
  centre <- colMeans(x$global_scores[, c(xax, yax), drop = FALSE])
  species_centre <- colMeans(x$species_scores[, c(xax, yax), drop = FALSE])

  # Scale the arrows to the size of the hulls so that both are readable.
  arrows <- data.frame(
    variable = rownames(x$co),
    x = x$co[, xax], y = x$co[, yax]
  )
  span <- max(abs(c(hulls$x - centre[1], hulls$y - centre[2])))
  reach <- max(sqrt(arrows$x^2 + arrows$y^2))
  arrows$x <- centre[1] + arrows$x / reach * span * 0.8
  arrows$y <- centre[2] + arrows$y / reach * span * 0.8
  len <- sqrt((arrows$x - centre[1])^2 + (arrows$y - centre[2])^2)
  top <- order(len, decreasing = TRUE)[seq_len(min(n, nrow(arrows)))]
  labels <- arrows[top, ]

  ggplot2::ggplot() +
    ggplot2::geom_hline(yintercept = centre[2], colour = "grey40") +
    ggplot2::geom_vline(xintercept = centre[1], colour = "grey40") +
    ggplot2::geom_polygon(
      data = hulls,
      ggplot2::aes(
        x = .data[["x"]], y = .data[["y"]], fill = .data[["habitat"]]
      ),
      colour = "black", alpha = 0.8
    ) +
    ggplot2::scale_fill_manual(
      values = c("Reference habitat" = "white", "Species habitat" = "grey60"),
      name = NULL
    ) +
    ggplot2::annotate("point",
      x = species_centre[1], y = species_centre[2],
      shape = 21, fill = "white", size = 2
    ) +
    ggplot2::geom_segment(
      data = arrows,
      ggplot2::aes(
        x = centre[1], y = centre[2],
        xend = .data[["x"]], yend = .data[["y"]]
      ),
      arrow = grid::arrow(length = grid::unit(0.15, "cm"))
    ) +
    ggplot2::geom_text(
      data = labels,
      ggplot2::aes(
        x = .data[["x"]], y = .data[["y"]], label = .data[["variable"]]
      ),
      size = 3, vjust = -0.5
    ) +
    ggplot2::labs(x = axes[1], y = axes[2]) +
    ggplot2::theme_bw()
}

# Cells of `env` holding at least one presence point.
.presence_cells <- function(env, presence) {
  if (inherits(presence, "Spatial")) {
    presence <- sf::st_as_sf(presence)
  }
  if (inherits(presence, "sf") || inherits(presence, "sfc")) {
    presence <- terra::vect(presence)
  }
  if (inherits(presence, "SpatVector")) {
    if (!identical(terra::geomtype(presence), "points")) {
      stop("'presence' must contain points.", call. = FALSE)
    }
    if (!terra::same.crs(env, presence)) {
      presence <- terra::project(presence, env)
    }
    xy <- terra::crds(presence)
  } else if (is.matrix(presence) || is.data.frame(presence)) {
    if (ncol(presence) < 2) {
      stop("'presence' coordinates must have two columns (x, y).",
        call. = FALSE
      )
    }
    xy <- as.matrix(presence[, 1:2])
  } else {
    stop("'presence' must be an sf, SpatVector or Spatial* object, or a ",
      "matrix of coordinates.",
      call. = FALSE
    )
  }
  cells <- terra::cellFromXY(env, xy)
  unique(cells[!is.na(cells)])
}

# Drop the most outlying 1 - p rows, measuring how far each point is from
# the centroid by the empirical quantiles of its distances on both axes
# (as in CENFA::scatter()).
.trim_outliers <- function(xy, p) {
  if (p >= 1) {
    return(xy)
  }
  d <- sweep(xy, 2, colMeans(xy))
  outs <- sqrt(stats::ecdf(d[, 1])(d[, 1])^2 + stats::ecdf(d[, 2])(d[, 2])^2)
  xy[outs < stats::quantile(outs, p), , drop = FALSE]
}
