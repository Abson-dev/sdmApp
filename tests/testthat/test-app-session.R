# Saving the analysis of the interface to a file and opening it again.

session_helpers <- function() {
  env <- new.env()
  path <- system.file("shiny", "sdmApp", "modules", "session_file.R",
    package = "sdmApp"
  )
  sys.source(path, envir = env)
  env
}

test_that("rasters are packed at any depth and other objects kept", {
  s <- session_helpers()
  r <- terra::rast(extdata("bio1.tif"))
  x <- list(
    a = structure(list(map = r, none = NULL), class = "sdmApp_fit"),
    d = data.frame(x = 1:2), n = 1
  )
  file <- tempfile(fileext = ".rds")
  on.exit(unlink(file), add = TRUE)
  s$write_session(x, file)
  y <- s$read_session(file)
  expect_s3_class(y$a, "sdmApp_fit")
  expect_named(y$a, c("map", "none"))
  expect_equal(terra::values(y$a$map), terra::values(r))
  expect_identical(y[c("d", "n")], x[c("d", "n")])
})

test_that("models read from a file load the package they need", {
  local_mocked_bindings(
    requireNamespace = function(...) FALSE, .package = "base"
  )
  for (engine in c("maxnet", "randomForest")) {
    model <- structure(list(), class = engine)
    expect_error(sdmApp:::predict_sdm(model, data.frame(x = 1)), engine)
  }
})

test_that("other files are refused with a clear message", {
  s <- session_helpers()
  file <- tempfile(fileext = ".rds")
  on.exit(unlink(file), add = TRUE)
  writeLines("text", file)
  expect_error(s$read_session(file), "not an sdmApp session")
  saveRDS(list(1), file)
  expect_error(s$read_session(file), "not an sdmApp session")
  s$write_session(list(), file)
  x <- readRDS(file)
  x$format <- 99L
  saveRDS(x, file)
  expect_error(s$read_session(file), "Update sdmApp")
})

test_that("sessions cannot be opened on a server by default", {
  s <- session_helpers()
  old <- options(sdmApp.open_sessions = NULL)
  on.exit(options(old), add = TRUE)
  expect_false(s$can_open_sessions())
  options(sdmApp.open_sessions = TRUE)
  expect_true(s$can_open_sessions())
})

test_that("an analysis continues from a session file", {
  skip_on_cran()
  ok <- tryCatch(
    {
      sdmApp:::.sdmApp_check_deps()
      TRUE
    },
    error = function(e) FALSE
  )
  skip_if_not(ok, "Packages needed by the interface are not installed.")
  old <- options(shiny.maxRequestSize = NULL, sdmApp.open_sessions = TRUE)
  on.exit(options(old), add = TRUE)
  # Not named `file`, a variable of the server function, which would hide it.
  session_path <- tempfile(fileext = ".rds")
  on.exit(unlink(session_path), add = TRUE)
  saved <- new.env()

  shiny::testServer(sdmApp(shiny.server = TRUE), {
    session$setInputs(load_example = 1)
    session$setInputs(vif_threshold = 10)
    vif_table()
    session$setInputs(
      block_size = 3000, number_fold = 3, allocation_fold = "random",
      block_button = 1
    )
    session$setInputs(
      `glm-predictors` = c("bio1", "bio12"), `glm-cv` = "spatial",
      `glm-k` = 3
    )
    session$setInputs(`glm-run` = 1)
    session$setInputs(
      `bioclim-predictors` = c("bio1", "bio12"), `bioclim-cv` = "random",
      `bioclim-k` = 3
    )
    session$setInputs(`bioclim-run` = 1)
    session$setInputs(
      ensemble_weight = "auc", ensemble_min_auc = 0, ensemble_run = 1
    )
    saved$code <- current_code()
    saved$map <- terra::values(ensemble()$prediction)
    saved$odmap <- odmap_table()
    file.copy(output$save_session, session_path)
  })
  expect_true(file.exists(session_path))

  shiny::testServer(sdmApp(shiny.server = TRUE), {
    # A model that the session does not have is discarded.
    session$setInputs(load_example = 1)
    session$setInputs(
      `domain-predictors` = "bio1", `domain-cv` = "random", `domain-k` = 2
    )
    expect_match(output$session_buttons$html, "Open session")
    open_session(session_path)
    session$flushReact()
    expect_identical(current_code(), saved$code)
    expect_named(fitted_models(), c("bioclim", "glm"))
    expect_equal(terra::values(ensemble()$prediction), saved$map)
    expect_identical(odmap_table(), saved$odmap)
    expect_match(output$odmap_button$html, "ODMAP")

    # The restored objects work: folds, maps, projection and new models.
    session$setInputs(test_fold = 1, `glm-map_type` = "probability")
    expect_type(output$sp_block$src, "character")
    expect_type(output$`glm-map`$src, "character")
    env_state$future <- env_state$env
    session$setInputs(`glm-projection-run` = 1)
    session$setInputs(`glm-projection-which` = "mess")
    expect_type(output$`glm-projection-summary`, "character")
    auc <- model_fits$glm()$auc
    session$setInputs(
      `glm-predictors` = c("bio1", "bio12"), `glm-cv` = "spatial",
      `glm-k` = 3
    )
    session$setInputs(`glm-run` = 2)
    expect_equal(model_fits$glm()$auc, auc)

    # A wrong file changes nothing.
    writeLines("text", session_path)
    expect_false(open_session(session_path))
    expect_named(fitted_models(), c("bioclim", "glm"))
  })
})
