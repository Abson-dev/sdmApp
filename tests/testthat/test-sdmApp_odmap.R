test_that("sdmApp_odmap fills in what the models tell", {
  skip_if_not_installed("dismo")
  h <- app_helpers()
  env <- small_env(h)
  occ <- small_occ(h, env, n = 300)
  species <- "Faidherbia.albida"
  glm <- sdmApp_fit(env, occ, species, "glm",
    k = 3, params = list(quadratic = TRUE)
  )
  bioclim <- sdmApp_fit(env[[1:2]], occ, species, "bioclim", k = 3)

  odmap <- sdmApp_odmap(glm, info = c(o_location_1 = "Niakhar, Senegal"))
  expect_s3_class(odmap, "sdmApp_odmap")
  expect_equal(nrow(odmap), 84)
  expect_false(anyDuplicated(odmap$id) > 0)
  value <- function(id, x = odmap) x$Value[x$id == id]
  expect_identical(value("o_taxon_1"), "Faidherbia albida")
  expect_identical(value("o_location_1"), "Niakhar, Senegal")
  expect_identical(value("d_pred_1"), "bio1, bio12, Elev")
  expect_identical(value("d_pred_5"), "WGS 84 (EPSG:4326)")
  expect_match(value("m_settings_1"), "quadratic (TRUE)", fixed = TRUE)
  expect_match(value("d_bio_6"), paste(sum(glm$data$pa == 1), "presences"))
  expect_match(
    value("a_perform_2"), sprintf("AUC %.3f", mean(glm$auc)),
    fixed = TRUE
  )
  # What the models do not tell is left to complete.
  expect_identical(value("o_concept_1"), "")
  expect_identical(value("d_bio_5"), "")
  expect_identical(value("d_proj_2"), "")
  expect_output(print(odmap), "To complete: Study title \\(o_authorship_1\\)")
  expect_output(print(odmap[1:2, 1:3]), "Authorship")

  # Several models, then their ensemble and its projection.
  several <- sdmApp_odmap(list(glm, bioclim))
  expect_match(value("d_pred_1", several), "Bioclim: bio1, bio12")
  expect_identical(value("m_selection_2", several), "")
  ensemble <- sdmApp_ensemble(list(glm, bioclim), min_auc = 0)
  projection <- sdmApp_project(ensemble, env)
  full <- sdmApp_odmap(ensemble, projection)
  expect_match(value("m_selection_2", full), "cross-validated AUC")
  expect_match(value("a_perform_2", full), "Ensemble (pooled", fixed = TRUE)
  expect_match(value("p_uncertainty_5", full), "MESS")
  expect_identical(value("d_proj_2", full), value("o_scale_1", full))

  expect_error(sdmApp_odmap(1), "sdmApp_fit")
  expect_error(sdmApp_odmap(list()), "sdmApp_fit")
  expect_error(sdmApp_odmap(glm, env), "sdmApp_project")
  expect_error(sdmApp_odmap(glm, info = c(nope = "x")), "Unknown: nope")
  expect_error(sdmApp_odmap(glm, info = "x"), "named")
})

test_that("the interface completes the protocol with its own steps", {
  h <- app_helpers()
  steps <- list(
    env = list(type = "worldclim", res = 10),
    occ = list(
      type = "gbif", gbif_species = "Faidherbia albida", limit = 2000,
      background = 500, buffer = 50
    ),
    thin = c(5, 1), vif = 10, blocks = list(type = "cluster", k = 4),
    models = list(list(
      method = "glm", spatial = TRUE, tuning = list(metric = "tss")
    )),
    future = list(
      type = "cmip6", model = "MIROC6", ssp = "245", time = "2041-2060"
    )
  )
  info <- h$odmap_info(steps, projected = TRUE)
  expect_true(all(names(info) %in% sdmApp:::odmap_elements()$id))
  expect_match(info$d_bio_4, "up to 2000 records")
  expect_match(info$d_bio_9, "at least 5 km")
  expect_match(info$d_bio_11, "within 50 km")
  expect_match(info$d_pred_2, "10 arc-minutes")
  expect_match(info$m_multicol_1, "threshold 10")
  expect_match(info$d_part_2, "4-fold cross-validation on environmental")
  expect_match(info$m_selection_1, "best mean TSS")
  expect_match(info$d_proj_6, "MIROC6.*SSP245")

  # Folds changed since the model was fitted, nothing projected.
  steps$models[[1]]$stale <- TRUE
  info <- h$odmap_info(steps)
  expect_null(info$d_part_2)
  expect_null(info$d_proj_1)
  expect_length(h$odmap_info(list(env = list(type = "files"))), 0)
})
