# Data Upload tab, continued: downloading predictors from WorldClim and
# occurrences from GBIF, and loading projection layers (for example a
# future climate scenario). The UI is included by ui_import_data.R.

cmip6_models <- c(
  "ACCESS-CM2", "BCC-CSM2-MR", "CMCC-ESM2", "EC-Earth3-Veg", "GISS-E2-1-G",
  "INM-CM5-0", "IPSL-CM6A-LR", "MIROC6", "MPI-ESM1-2-HR", "MRI-ESM2-0",
  "UKESM1-0-LL"
)

download_extent <- reactive({
  e <- c(input$dl_xmin, input$dl_xmax, input$dl_ymin, input$dl_ymax)
  validate(need(
    all(is.finite(e)) && e[1] < e[2] && e[3] < e[4],
    "Enter a valid extent (xmin < xmax, ymin < ymax), in degrees."
  ))
  e
})

observeEvent(input$dl_use_env, {
  req(env_state$env)
  e <- round(lonlat_extent(env_state$env), 4)
  updateNumericInput(session, "dl_xmin", value = e[1])
  updateNumericInput(session, "dl_xmax", value = e[2])
  updateNumericInput(session, "dl_ymin", value = e[3])
  updateNumericInput(session, "dl_ymax", value = e[4])
})

# Run a download, reporting failures (for example no internet connection)
# as a notification instead of crashing the session.
with_download <- function(message, expr) {
  tryCatch(
    shiny::withProgress(message = message, expr),
    error = function(e) {
      shiny::showNotification(paste(message, "failed:", conditionMessage(e)),
        type = "error", duration = NULL
      )
      NULL
    }
  )
}

observeEvent(input$wc_current, {
  e <- download_extent()
  res <- as.numeric(input$wc_res)
  env <- with_download(
    "Downloading WorldClim",
    sdmApp::sdmApp_worldclim(e, res = res, path = download_dir())
  )
  req(env)
  env_state$env <- env
  env_state$paths <- NULL
  env_state$source <- list(type = "worldclim", extent = e, res = res)
  updateSelectInput(session, "layer", choices = names(env))
  showNotification(
    sprintf("Loaded %d WorldClim layers.", terra::nlyr(env)),
    type = "message"
  )
})

# Distance (km) around the presences within which background points are
# drawn; NULL for the whole area.
background_buffer <- reactive({
  b <- input$gbif_buffer
  if (is.null(b) || is.na(b) || b <= 0) NULL else b
})

observeEvent(input$gbif_run, {
  if (is.null(env_state$env)) {
    showNotification(
      paste(
        "Load or download the environmental variables first: they define",
        "the area and the background points."
      ),
      type = "warning"
    )
    return()
  }
  name <- trimws(input$gbif_species)
  req(nzchar(name))
  extent <- lonlat_extent(env_state$env)
  table <- with_download("Downloading GBIF occurrences", {
    presence <- sdmApp::sdmApp_gbif(name, extent, limit = input$gbif_limit)
    pts <- terra::project(
      terra::vect(presence, geom = c("lon", "lat"), crs = "EPSG:4326"),
      terra::crs(env_state$env)
    )
    sdmApp::sdmApp_background(terra::crds(pts), env_state$env,
      n = input$gbif_background, species = name, buffer = background_buffer()
    )
  })
  req(table)
  species_col <- make.names(name)
  occ_state$table <- table
  occ_state$thin <- NULL
  occ_state$path <- NULL
  occ_state$lon <- "x"
  occ_state$lat <- "y"
  occ_state$species <- species_col
  occ_state$source <- list(
    type = "gbif", gbif_species = name, extent = extent,
    limit = input$gbif_limit, background = input$gbif_background,
    buffer = background_buffer()
  )
  spatial_state$autocor <- NULL
  spatial_state$blocks <- NULL
  showNotification(
    sprintf(
      "Loaded %d GBIF presences and %d background points for '%s'.",
      sum(table[[species_col]] == 1), sum(table[[species_col]] == 0), name
    ),
    type = "message", duration = 10
  )
})

shinyFiles::shinyFileChoose(input, "future_files",
  session = session,
  roots = file_roots, filetypes = raster_file_types()
)

observeEvent(input$load_future, {
  req(is.list(input$future_files))
  paths <- shinyFiles::parseFilePaths(file_roots, input$future_files)$datapath
  # The layers that are categorical in the current conditions.
  env <- env_state$env
  categorical <- if (!is.null(env)) names(env)[terra::is.factor(env)]
  future <- tryCatch(
    sdmApp::sdmApp_read_layers(paths, categorical = categorical),
    error = function(e) {
      showNotification(paste(
        "Loading the projection layers failed:",
        conditionMessage(e)
      ), type = "error", duration = NULL)
      NULL
    }
  )
  req(future)
  env_state$future <- future
  env_state$future_source <- list(
    type = "files", paths = paths, categorical = categorical
  )
})

observeEvent(input$wc_future, {
  req(env_state$env)
  src <- env_state$source
  res <- if (!is.null(src) && src$type == "worldclim") src$res else 10
  extent <- lonlat_extent(env_state$env)
  # Layers on another grid than the current ones are resampled onto it, so
  # that change maps can be computed.
  future <- with_download(
    "Downloading CMIP6 projections",
    sdmApp::sdmApp_cmip6(extent,
      model = input$cmip_model, ssp = input$cmip_ssp,
      time = input$cmip_time, res = res, path = download_dir(),
      template = env_state$env
    )
  )
  req(future)
  env_state$future <- future
  env_state$future_source <- list(
    type = "cmip6", extent = extent, model = input$cmip_model,
    ssp = input$cmip_ssp, time = input$cmip_time, res = res
  )
})

output$future_info <- renderUI({
  f <- env_state$future
  if (is.null(f)) {
    return(p("No projection layers loaded."))
  }
  same_grid <- !is.null(env_state$env) &&
    terra::compareGeom(f, env_state$env, stopOnError = FALSE)
  p(
    "Projection layers:", paste(names(f), collapse = ", "), ".",
    if (same_grid) {
      "Same grid as the current layers: change maps are available."
    } else {
      "Different grid from the current layers: only projected maps."
    }
  )
})

download_data_panel <- fluidRow(
  sidebarPanel(
    width = 6,
    h4("Download data (internet connection needed)"),
    p(
      "Bioclimatic variables from WorldClim 2.1 (Fick and Hijmans, 2017)",
      "and occurrences from GBIF. Climate layers are kept until R is closed,",
      "unless the option sdmApp.download_dir gives a folder to keep them in."
    ),
    fluidRow(
      column(3, numericInput("dl_xmin", "Lon min", value = NA)),
      column(3, numericInput("dl_xmax", "Lon max", value = NA)),
      column(3, numericInput("dl_ymin", "Lat min", value = NA)),
      column(3, numericInput("dl_ymax", "Lat max", value = NA))
    ),
    actionButton("dl_use_env", "Use the extent of the loaded rasters"),
    tags$hr(),
    selectInput(
      "wc_res", "WorldClim resolution",
      c("10 arc-minutes" = 10, "5 arc-minutes" = 5, "2.5 arc-minutes" = 2.5)
    ),
    actionButton("wc_current", "Download current climate",
      class = "btn-primary"
    ),
    tags$hr(),
    textInput("gbif_species", "Species (scientific name)",
      placeholder = "Faidherbia albida"
    ),
    fluidRow(
      column(6, numericInput("gbif_limit", "Maximum GBIF records",
        value = 2000, min = 10, max = 100000
      )),
      column(6, numericInput("gbif_background", "Background points",
        value = 1000, min = 10, max = 100000
      ))
    ),
    numericInput("gbif_buffer",
      "Draw the background within (km of a presence; 0 = whole area)",
      value = 0, min = 0
    ),
    p(
      "GBIF records are presences only: random background points are",
      "added as absences, within the area of the environmental layers or",
      "within the distance above (VanDerWal et al. 2009). Weighting",
      "presences and background equally (GLM and BRT pages) is recommended."
    ),
    actionButton("gbif_run", "Download occurrences", class = "btn-primary")
  ),
  sidebarPanel(
    width = 6,
    h4("Projection layers (optional)"),
    p(
      "Layers to project the models onto, for example a future climate.",
      "They must have the same names as the predictors."
    ),
    shinyFiles::shinyFilesButton("future_files", "Raster selection",
      "Please select the projection layers",
      multiple = TRUE
    ),
    actionButton("load_future", "Load projection layers",
      class = "btn-primary"
    ),
    tags$hr(),
    p("Or download a CMIP6 scenario for the area of the current layers:"),
    selectInput("cmip_model", "Global climate model", cmip6_models,
      selected = "MPI-ESM1-2-HR"
    ),
    selectInput("cmip_ssp", "Scenario",
      c(
        "SSP1-2.6" = "126", "SSP2-4.5" = "245", "SSP3-7.0" = "370",
        "SSP5-8.5" = "585"
      ),
      selected = "245"
    ),
    selectInput("cmip_time", "Period",
      c("2021-2040", "2041-2060", "2061-2080", "2081-2100"),
      selected = "2041-2060"
    ),
    actionButton("wc_future", "Download future climate",
      class = "btn-primary"
    ),
    uiOutput("future_info")
  )
)
