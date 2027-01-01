# The R-Code tab writes a script that reproduces the analysis done in the
# interface: running it must give the same results as the interface.

test_that("the generated script reproduces the analysis of the interface", {
  skip_on_cran()
  ok <- tryCatch(
    {
      sdmApp:::.sdmApp_check_deps()
      TRUE
    },
    error = function(e) FALSE
  )
  skip_if_not(ok, "Packages needed by the interface are not installed.")

  # Real files, as a user would load them.
  dir <- tempfile("sdmApp-script")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  occ_path <- file.path(dir, "occurrences.csv")
  occ <- utils::read.csv2(extdata("Niakhar.csv"))[1:600, ]
  utils::write.table(occ, occ_path, sep = ";", dec = ",", row.names = FALSE)
  env_paths <- extdata(c("bio1.tif", "bio12.tif", "Elev.tif"))
  future_path <- file.path(dir, "bio1.tif")
  warmer <- terra::rast(env_paths)
  warmer[["bio1"]] <- warmer[["bio1"]] + 1
  terra::writeRaster(warmer[["bio1"]], future_path)
  future_paths <- c(future_path, env_paths[2:3])

  old <- options(shiny.maxRequestSize = NULL)
  on.exit(options(old), add = TRUE)
  app <- sdmApp(shiny.server = TRUE)
  h <- app_helpers()

  shiny::testServer(app, {
    # Data, set as the Data Upload tab does.
    env_state$env <- sdmApp_read_layers(env_paths)
    env_state$paths <- env_paths
    env_state$source <- list(type = "files", categorical = NULL)
    occ_state$table <- h$read_occurrences(occ_path, "text")
    occ_state$path <- occ_path
    occ_state$source <- list(
      type = "file", file_type = "text", sep = ";", dec = ","
    )
    occ_state$lon <- "X_WGS84"
    occ_state$lat <- "Y_WGS84"
    occ_state$species <- "Faidherbia.albida"
    env_state$future <- sdmApp_read_layers(future_paths)
    env_state$future_source <- list(type = "files", paths = future_paths)

    # Every analysis step.
    session$setInputs(thin_distance = 0.05, thin_run = 1)
    cor_matrix()
    session$setInputs(vif_threshold = 10)
    vif_table()
    enfa()
    session$setInputs(
      block_size = 3000, number_fold = 3, allocation_fold = "random",
      block_button = 1
    )
    session$setInputs(
      `glm-predictors` = c("bio1", "bio12"), `glm-cv` = "spatial",
      `glm-k` = 3
    )
    # Settings chosen by tuning, then used for the fit.
    session$setInputs(
      `glm-tune_metric` = "tss", `glm-use_tuned` = "tuned", `glm-tune` = 1
    )
    expect_type(output$`glm-tune_results`, "character")
    session$setInputs(`glm-run` = 1)
    expect_identical(model_fits$glm()$settings$tuning$metric, "tss")
    session$setInputs(`glm-null_n` = 9, `glm-null_run` = 1)
    expect_type(output$`glm-null_summary`, "character")
    expect_type(output$`glm-null_plot`$src, "character")
    session$setInputs(
      `bioclim-predictors` = c("bio1", "bio12", "Elev"),
      `bioclim-cv` = "random", `bioclim-k` = 4
    )
    session$setInputs(`bioclim-run` = 1)
    session$setInputs(
      ensemble_weight = "tss", ensemble_min_auc = 0, ensemble_run = 1
    )
    ensemble()
    session$setInputs(`glm-projection-run` = 1, `glm-projection-which` = "mess")
    output$`glm-projection-summary`
    session$setInputs(`ensemble_projection-run` = 1)
    session$setInputs(`ensemble_projection-which` = "mess")
    output$`ensemble_projection-summary`

    code <- current_code()
    steps <- steps_done()
    expect_true(all(steps$Included[steps$Step != "Spatial autocorrelation"]))
    expect_type(output$code_steps, "character")
    expect_match(output$ui_code$html, "Save script")
    expect_match(output$ui_code$html, "Download report")

    # Run the script on its own (sdmApp is already loaded).
    script <- new.env(parent = globalenv())
    eval(parse(text = code[code != "library(sdmApp)"]), envir = script)

    expect_true(any(grepl("tuning_glm <- sdmApp_tune(", code, fixed = TRUE)))
    expect_true(any(grepl("sdmApp_null(fit_glm, n = 9)", code, fixed = TRUE)))
    expect_equal(
      script$fit_glm$settings$params, model_fits$glm()$settings$params
    )
    expect_equal(nrow(script$occ), nrow(occ_sf()))
    expect_equal(script$blocks$folds_ids, spatial_state$blocks$folds_ids)
    expect_equal(
      script$fit_glm$fold_metrics, model_fits$glm()$fold_metrics
    )
    expect_equal(
      script$fit_bioclim$fold_metrics, model_fits$bioclim()$fold_metrics
    )
    expect_equal(
      terra::values(script$fit_glm$prediction),
      terra::values(model_fits$glm()$prediction)
    )
    expect_equal(script$ensemble$weights, ensemble()$weights)
    expect_equal(script$ensemble$metrics, ensemble()$metrics)
    expect_equal(
      terra::values(script$projection_ensemble$prediction),
      terra::values(sdmApp_project(ensemble(), env_state$future)$prediction)
    )
    expect_s3_class(script$projection_glm, "sdmApp_projection")
  })
})

test_that("the script flags models fitted on older occurrences", {
  h <- app_helpers()
  code <- h$analysis_script(list(
    version = "1", date = "today",
    occ = list(path = "occ.csv", lon = "x", lat = "y", species = "sp"),
    models = list(list(
      method = "glm", predictors = c("a", "b"), k = 5, spatial = TRUE,
      stale = TRUE
    ))
  ))
  expect_true(any(grepl("fitted before the occurrences", code)))
  expect_true(any(grepl("blocks that have since been reset", code)))
  expect_true(any(grepl("k = 5", code, fixed = TRUE)))
  balanced <- h$analysis_script(list(
    version = "1", date = "today",
    occ = list(path = "occ.csv", lon = "x", lat = "y", species = "sp"),
    models = list(
      list(method = "glm", predictors = "a", k = 5, params = list(
        balanced = TRUE
      )),
      list(
        method = "brt", predictors = "a", k = 5,
        params = list(tree_complexity = 5, balanced = TRUE),
        tuning = list(metric = "auc")
      )
    )
  ))
  text <- paste(balanced, collapse = " ")
  expect_match(text, "params = list(balanced = TRUE)", fixed = TRUE)
  expect_match(text, "c(tuning_brt$best, list(balanced = TRUE))",
    fixed = TRUE
  )
  # The script parses.
  expect_silent(parse(text = code))
})

test_that("the script records downloads from WorldClim, GBIF and CMIP6", {
  h <- app_helpers()
  e <- c(-17.6, -11.3, 12.2, 16.8)
  code <- h$analysis_script(list(
    version = "1", date = "today",
    env = list(type = "worldclim", extent = e, res = 10),
    occ = list(
      type = "gbif", gbif_species = "Faidherbia albida", extent = e,
      limit = 2000, background = 500, buffer = 50, lon = "x", lat = "y",
      species = "Faidherbia.albida"
    ),
    future = list(
      type = "cmip6", extent = e, model = "MIROC6", ssp = "245",
      time = "2041-2060", res = 10
    ),
    projections = character()
  ))
  text <- paste(code, collapse = "\n")
  expect_match(text,
    "sdmApp_worldclim(\n  extent = c(-17.6, -11.3, 12.2, 16.8)",
    fixed = TRUE
  )
  expect_match(text, "\"Faidherbia albida\", extent = c(-17.6", fixed = TRUE)
  expect_match(text, "n = 500, species = \"Faidherbia albida\"", fixed = TRUE)
  expect_match(text, "path = tempdir(), template = env", fixed = TRUE)
  expect_match(text, "buffer = 50", fixed = TRUE)
  expect_silent(parse(text = code))

  # A download folder chosen by the user is written to the script.
  old <- options(sdmApp.download_dir = "my-climate")
  on.exit(options(old), add = TRUE)
  expect_identical(h$download_dir(), "my-climate")
  code <- h$script_env(list(type = "worldclim", extent = e, res = 10))
  expect_match(paste(code, collapse = "\n"), "my-climate\"", fixed = TRUE)
  expect_no_match(paste(code, collapse = "\n"), "tempdir()", fixed = TRUE)
})

test_that("environmental folds are created and reproduced by the script", {
  skip_on_cran()
  ok <- tryCatch(
    {
      sdmApp:::.sdmApp_check_deps()
      TRUE
    },
    error = function(e) FALSE
  )
  skip_if_not(ok, "Packages needed by the interface are not installed.")
  dir <- tempfile("sdmApp-clusters")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  occ_path <- file.path(dir, "occurrences.csv")
  occ <- utils::read.csv2(extdata("Niakhar.csv"))[1:400, ]
  utils::write.table(occ, occ_path, sep = ";", dec = ",", row.names = FALSE)
  env_paths <- extdata(c("bio1.tif", "bio12.tif", "Elev.tif"))

  app <- sdmApp(shiny.server = TRUE)
  h <- app_helpers()
  shiny::testServer(app, {
    env_state$env <- sdmApp_read_layers(env_paths)
    env_state$paths <- env_paths
    env_state$source <- list(type = "files", categorical = NULL)
    occ_state$table <- h$read_occurrences(occ_path, "text")
    occ_state$path <- occ_path
    occ_state$source <- list(
      type = "file", file_type = "text", sep = ";", dec = ","
    )
    occ_state$lon <- "X_WGS84"
    occ_state$lat <- "Y_WGS84"
    occ_state$species <- "Faidherbia.albida"

    session$setInputs(fold_method = "cluster", number_fold = 3)
    session$setInputs(block_button = 1)
    expect_s3_class(spatial_state$blocks, "cv_cluster")
    expect_match(output$folds_status$html, "3 environmental clusters")
    expect_type(output$sp_block$src, "character")

    session$setInputs(
      `glm-predictors` = c("bio1", "bio12"), `glm-cv` = "spatial"
    )
    session$setInputs(`glm-run` = 1)
    expect_true(model_fits$glm()$settings$spatial)

    code <- current_code()
    expect_true(any(grepl("sdmApp_cluster_folds(", code, fixed = TRUE)))
    steps <- steps_done()
    expect_match(
      steps$Details[steps$Step == "Cross-validation folds"], "environmental"
    )
    script <- new.env(parent = globalenv())
    eval(parse(text = code[code != "library(sdmApp)"]), envir = script)
    expect_equal(script$blocks$folds_ids, spatial_state$blocks$folds_ids)
    expect_equal(
      script$fit_glm$fold_metrics, model_fits$glm()$fold_metrics
    )
  })
})

test_that("the example data load in one click and the script rebuilds them", {
  skip_on_cran()
  ok <- tryCatch(
    {
      sdmApp:::.sdmApp_check_deps()
      TRUE
    },
    error = function(e) FALSE
  )
  skip_if_not(ok, "Packages needed by the interface are not installed.")
  app <- sdmApp(shiny.server = TRUE)
  shiny::testServer(app, {
    expect_false(has_data())
    session$setInputs(load_example = 1)
    expect_true(has_data())
    expect_equal(terra::nlyr(env()), 5)
    expect_equal(nrow(occ_state$table), 1500)
    expect_match(output$ui_import_data$html, "Try with example data")

    session$setInputs(
      `glm-predictors` = c("bio1", "bio12"), `glm-cv` = "random",
      `glm-k` = 3
    )
    session$setInputs(`glm-run` = 1)
    code <- current_code()
    expect_true(any(grepl("system.file(\"extdata\"", code, fixed = TRUE)))
    expect_false(any(grepl(.libPaths()[1], code, fixed = TRUE)))
    steps <- steps_done()
    expect_identical(steps$Details[1], "example data")

    script <- new.env(parent = globalenv())
    eval(parse(text = code[code != "library(sdmApp)"]), envir = script)
    expect_equal(
      sf::st_coordinates(script$occ), sf::st_coordinates(occ_sf())
    )
    expect_equal(
      script$fit_glm$fold_metrics, model_fits$glm()$fold_metrics
    )
  })
})

test_that("the script keeps track of categorical layers", {
  h <- app_helpers()
  code <- function(x) paste(x, collapse = "\n")
  future <- list(type = "files", paths = "land use.tif")
  expect_no_match(code(h$script_future(future)), "categorical")
  future$categorical <- "land.use"
  expect_match(
    code(h$script_future(future)), 'categorical = "land.use"', fixed = TRUE
  )
  expect_match(code(h$script_collinearity(TRUE, NULL)), "layerCor(env,",
    fixed = TRUE
  )
  expect_match(
    code(h$script_collinearity(TRUE, NULL, categorical = TRUE)),
    "layerCor(env[[which(!terra::is.factor(env))]],",
    fixed = TRUE
  )
})

test_that("correlations leave categorical layers out", {
  h <- app_helpers()
  env <- small_env(h)
  cover <- terra::as.factor(env[[1]] > 0)
  names(cover) <- "cover"
  expect_equal(
    h$correlation_matrix(c(env, cover)), h$correlation_matrix(env)
  )
})
