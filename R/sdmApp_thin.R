#' Spatial thinning of occurrence records
#'
#' Removes presence records until no two of them are closer than `distance`
#' kilometres, to reduce the effect of uneven sampling effort (records
#' clustered around roads, towns or field stations).
#'
#' The algorithm is the one of the \pkg{spThin} package (Aiello-Lammens et
#' al. 2015): the record with the most neighbours closer than `distance` is
#' removed, ties being broken at random, until no record has such a
#' neighbour. This keeps more records than dropping them in a random order.
#' Distances are great-circle distances for geographic coordinates and
#' Euclidean distances otherwise.
#'
#' Thinning is meant for presence-only records, used with background
#' points (for example GBIF occurrences). With presence/absence survey data,
#' thinning only the presences leaves the absences dense where presences
#' were removed, which biases models towards absence in well-surveyed
#' areas: thin both (no `column`) or neither.
#'
#' @param x An `sf` object of points.
#' @param distance Minimum distance between two kept records, in
#'   kilometres.
#' @param column Optional name of a 0/1 column of `x`. When given, only the
#'   rows where it equals 1 (the presences) are thinned; absences and
#'   background points are all kept.
#' @param seed Seed of the random number generator used to break ties, so
#'   the result is reproducible. `NULL` leaves the generator untouched.
#'
#' @return `x` without the removed records, rows in their original order.
#'   The attribute `"thinned"` gives the number of records removed.
#'
#' @references Aiello-Lammens, M. E., Boria, R. A., Radosavljevic, A.,
#'   Vilela, B. and Anderson, R. P. (2015). spThin: an R package for
#'   spatial thinning of species occurrence records for use in ecological
#'   niche models. *Ecography*, 38, 541--545.
#'   \doi{10.1111/ecog.01132}
#'
#' @examples
#' occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'   package = "sdmApp"
#' ))
#' occ <- sf::st_as_sf(occ, coords = c("X_WGS84", "Y_WGS84"), crs = 4326)
#' thinned <- sdmApp_thin(occ, distance = 1, column = "Faidherbia.albida")
#' attr(thinned, "thinned")
#' @export
sdmApp_thin <- function(x, distance, column = NULL, seed = 1994) {
  if (!inherits(x, "sf")) {
    stop("'x' must be an sf object of points.", call. = FALSE)
  }
  bad_distance <- !is.numeric(distance) || length(distance) != 1L ||
    is.na(distance) || distance < 0
  if (bad_distance) {
    stop("'distance' must be a single non-negative number (kilometres).",
      call. = FALSE
    )
  }
  crs <- sf::st_crs(x)
  if (is.na(crs)) {
    stop("'x' has no coordinate reference system.", call. = FALSE)
  }
  dist <- distance * 1000
  if (!isTRUE(sf::st_is_longlat(x))) {
    unit <- crs$units_gdal
    if (!identical(unit, "metre")) {
      stop("The coordinate reference system of 'x' is not in metres.",
        call. = FALSE
      )
    }
  }

  if (is.null(column)) {
    candidates <- seq_len(nrow(x))
  } else {
    if (!column %in% names(x)) {
      stop("'", column, "' is not a column of 'x'.", call. = FALSE)
    }
    candidates <- which(x[[column]] == 1)
  }

  drop <- integer()
  if (length(candidates) > 1L && dist > 0) {
    nb <- sf::st_is_within_distance(x[candidates, ], dist = dist)
    nb <- lapply(seq_along(nb), function(i) setdiff(nb[[i]], i))
    count <- lengths(nb)
    kept <- rep(TRUE, length(nb))
    if (!is.null(seed)) {
      # Restore the caller's random number generator state on exit.
      rng <- ".Random.seed"
      old <- if (exists(rng, globalenv())) get(rng, globalenv())
      on.exit(
        if (is.null(old)) {
          rm(list = rng, envir = globalenv())
        } else {
          assign(rng, old, envir = globalenv())
        },
        add = TRUE
      )
      set.seed(seed)
    }
    while (any(count > 0L)) {
      worst <- which(count == max(count))
      i <- if (length(worst) == 1L) worst else sample(worst, 1L)
      kept[i] <- FALSE
      count[i] <- 0L
      j <- nb[[i]][kept[nb[[i]]]]
      count[j] <- count[j] - 1L
    }
    drop <- candidates[!kept]
  }

  out <- if (length(drop)) x[-drop, ] else x
  attr(out, "thinned") <- length(drop)
  out
}
