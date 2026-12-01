cluster_data <- function() {
  path <- function(f) system.file("extdata", f, package = "sdmApp")
  env <- sdmApp_read_layers(path(c("bio1.tif", "bio12.tif")))
  occ <- utils::read.csv2(path("Niakhar.csv"))[1:400, ]
  occ <- sdmApp_occurrences(occ, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
    crs = terra::crs(env)
  )
  list(env = env, occ = occ)
}

test_that("environmental folds match blockCV on complete data", {
  skip_on_cran()
  skip_if_not_installed("blockCV")
  d <- cluster_data()
  folds <- sdmApp_cluster_folds(d$occ, d$env, "Faidherbia.albida", k = 3)
  set.seed(1994)
  direct <- blockCV::cv_cluster(
    x = d$occ, column = "Faidherbia.albida", r = d$env, k = 3,
    biomod2 = FALSE, progress = FALSE, report = FALSE
  )
  expect_identical(folds$folds_ids, direct$folds_ids)
  expect_identical(folds$folds_list, direct$folds_list)
  expect_equal(folds$dropped, 0)
  # Reproducible.
  expect_identical(
    sdmApp_cluster_folds(d$occ, d$env, "Faidherbia.albida", k = 3)$folds_ids,
    folds$folds_ids
  )
})

test_that("points without predictor values get no fold", {
  skip_on_cran()
  skip_if_not_installed("blockCV")
  skip_if_not(app_deps_available(c("terra", "dismo")))
  d <- cluster_data()
  # A presence outside the rasters (no predictor values), as on a coast.
  outside <- d$occ[1, ]
  sf::st_geometry(outside) <- sf::st_sfc(sf::st_point(c(-10, 10)),
    crs = sf::st_crs(d$occ)
  )
  outside$Faidherbia.albida <- 1
  occ <- rbind(d$occ[1:200, ], outside, d$occ[201:400, ])

  folds <- sdmApp_cluster_folds(occ, d$env, "Faidherbia.albida", k = 3)
  expect_length(folds$folds_ids, nrow(occ))
  expect_true(is.na(folds$folds_ids[201]))
  expect_false(anyNA(folds$folds_ids[-201]))
  expect_equal(folds$dropped, 1)
  # folds_list refers to rows of `occ`, without the point.
  rows <- sort(unlist(lapply(folds$folds_list, `[[`, 2)))
  expect_identical(rows, setdiff(seq_len(nrow(occ)), 201L))
  for (i in seq_along(folds$folds_list)) {
    expect_true(all(folds$folds_ids[folds$folds_list[[i]][[2]]] == i))
  }

  # Models and the fold explorer use the folds.
  fit <- sdmApp_fit(d$env, occ, "Faidherbia.albida", "glm",
    fold_ids = folds$folds_ids, uncertainty = FALSE
  )
  expect_equal(nrow(fit$fold_metrics), 3)
  expect_s3_class(sdmApp_fold_Explorer(folds, d$env, occ, 1), "ggplot")
})

test_that("sdmApp_cluster_folds validates its input", {
  skip_if_not_installed("blockCV")
  d <- cluster_data()
  expect_error(
    sdmApp_cluster_folds(as.data.frame(d$occ), d$env, "Faidherbia.albida"),
    "sf object"
  )
  expect_error(
    sdmApp_cluster_folds(d$occ[1:2, ], d$env, "Faidherbia.albida", k = 3),
    "Fewer points"
  )
})
