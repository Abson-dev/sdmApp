#' Environmental cross-validation folds
#'
#' Groups occurrence points into `k` folds by k-means clustering of their
#' predictor values, with [blockCV::cv_cluster()], so that each test fold
#' holds environmental conditions the model was not fitted on, as when
#' projecting to a future climate (Roberts et al. 2017).
#'
#' Points falling on cells without values in every layer of `env` (for
#' example on coasts) cannot be clustered: they are left out of the
#' clustering and get no fold (`NA` in `folds_ids`), which [sdmApp_fit()]
#' ignores, as it ignores such points anyway. The clustering is seeded with
#' [set.seed()], as `blockCV::cv_cluster()` does not use its `seed`
#' argument for point data.
#'
#' @param occ An `sf` object of presence (1) and absence or background (0)
#'   points, for example from [sdmApp_occurrences()].
#' @param env A `SpatRaster` of the predictors.
#' @param column Name of the 0/1 column of `occ`.
#' @param k Number of folds.
#' @param seed Seed of the clustering.
#'
#' @return A `cv_cluster` object of \pkg{blockCV} whose `folds_ids` has one
#'   entry per row of `occ` (`NA` for points without predictor values) and
#'   whose `folds_list` refers to rows of `occ`, to pass to the `fold_ids`
#'   argument of [sdmApp_fit()] or [sdmApp_tune()]. Its `dropped` element
#'   gives the number of points without predictor values.
#'
#' @references Roberts, D. R., Bahn, V., Ciuti, S., et al. (2017).
#'   Cross-validation strategies for data with temporal, spatial,
#'   hierarchical, or phylogenetic structure. *Ecography*, 40, 913--929.
#'   \doi{10.1111/ecog.02881}
#'
#' @examples
#' \donttest{
#' if (requireNamespace("blockCV", quietly = TRUE)) {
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
#'   folds <- sdmApp_cluster_folds(occ, env, "Faidherbia.albida", k = 4)
#'   table(folds$folds_ids)
#' }
#' }
#' @export
sdmApp_cluster_folds <- function(occ, env, column, k = 5, seed = 1994) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  if (!requireNamespace("blockCV", quietly = TRUE)) {
    stop("Environmental folds need the 'blockCV' package: ",
      "install.packages(\"blockCV\")",
      call. = FALSE
    )
  }
  if (!inherits(occ, "sf")) {
    stop("'occ' must be an sf object of points.", call. = FALSE)
  }
  values <- terra::extract(env, terra::vect(occ), ID = FALSE)
  ok <- which(stats::complete.cases(values))
  if (length(ok) < k) {
    stop("Fewer points with predictor values (", length(ok), ") than ",
      "folds (", k, ").",
      call. = FALSE
    )
  }
  set.seed(seed)
  cv <- blockCV::cv_cluster(
    x = occ[ok, ], column = column, r = env, k = k, biomod2 = FALSE,
    progress = FALSE, report = FALSE
  )
  ids <- rep(NA_integer_, nrow(occ))
  ids[ok] <- cv$folds_ids
  cv$folds_ids <- ids
  cv$folds_list <- lapply(cv$folds_list, function(fold) {
    lapply(fold, function(rows) ok[rows])
  })
  cv$dropped <- nrow(occ) - length(ok)
  cv
}
