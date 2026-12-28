# server.R is always sourced from the app directory (sdmApp() uses
# chdir = TRUE, and shiny-server runs apps from their folder).
app_dir <- getwd()

function(input, output, session) {
  # Per-session state ---------------------------------------------------------

  # env: current predictors; future: projection layers (optional);
  # source: how the predictors were obtained, for the R-Code tab.
  env_state <- reactiveValues(
    env = NULL, paths = NULL, future = NULL, source = NULL,
    future_source = NULL
  )
  occ_state <- reactiveValues(
    table = NULL, path = NULL, lon = NULL, lat = NULL, species = NULL,
    source = NULL, thin = NULL
  )
  spatial_state <- reactiveValues(autocor = NULL, blocks = NULL)
  # Analysis steps done so far, written to the script of the R-Code tab
  # (models and ensembles are read from their own results).
  code_state <- reactiveValues(
    correlation = FALSE, vif = NULL, enfa = FALSE, projections = character(),
    nulls = list(), compare = NULL
  )
  ui_state <- reactiveValues(
    preparation = "btn_preparation_1",
    models = "btn_models_1"
  )

  # Models and ensemble of a session file just opened (ui_session.R).
  restored <- reactiveVal(NULL)

  # Shared reactives ----------------------------------------------------------

  env <- reactive({
    req(env_state$env)
  })

  future_env <- reactive(env_state$future)

  species <- reactive({
    req(occ_state$species)
  })

  occ_sf <- reactive({
    req(occ_state$table, occ_state$species)
    sdmApp::sdmApp_occurrences(
      occ_state$table, occ_state$lon, occ_state$lat, occ_state$species,
      terra::crs(env())
    )
  })

  has_data <- reactive({
    !is.null(env_state$env) && !is.null(occ_state$species)
  })

  # Ecological-niche factor analysis on the presences.
  enfa <- reactive({
    req(has_data())
    occ <- occ_sf()
    result <- withProgress(
      message = "Ecological-niche factor analysis",
      sdmApp::sdmApp_enfa(env(), occ[occ[[species()]] == 1, ])
    )
    code_state$enfa <- TRUE
    result
  })

  # ENFA biplot (a ggplot): marginality against specialization axis `yax`.
  draw_enfa <- function(yax = 2) {
    sdmApp::sdmApp_enfa_plot(enfa(), yax = yax, n = terra::nlyr(env()))
  }

  # Shared UI helpers ---------------------------------------------------------

  no_data_ui <- function() {
    fluidRow(
      column(12, h3("No environmental variables or occurrence data available!"),
        class = "wb-header"
      ),
      column(12, p("Go to the Data Upload tab to load data."),
        class = "wb-header-hint"
      )
    )
  }

  # Vertical menu of buttons. `items` is a data frame with columns `label`
  # and `header` (NA when no header precedes the button). The active button,
  # stored in ui_state[[key]], is highlighted.
  menu_ui <- function(prefix, items, key) {
    out <- list()
    for (i in seq_len(nrow(items))) {
      id <- paste0(prefix, i)
      if (!is.na(items$header[[i]])) {
        header <- column(12, h4(items$header[[i]]), align = "center")
        out <- c(out, list(fluidRow(header)))
      }
      active <- identical(ui_state[[key]], id)
      style <- if (active) "btn-primary" else "btn-default"
      button <- actionButton(id, items$label[[i]],
        class = paste("btn-xs btn-block", style)
      )
      out <- c(out, list(fluidRow(column(12, button))))
    }
    tagList(out)
  }

  register_menu <- function(prefix, n, key) {
    lapply(seq_len(n), function(i) {
      id <- paste0(prefix, i)
      observeEvent(input[[id]], {
        ui_state[[key]] <- id
      })
    })
    invisible(NULL)
  }

  # Starting folders offered by the file choosers.
  file_roots <- c(
    Examples = example_data_dir,
    Home = normalizePath("~", winslash = "/", mustWork = FALSE),
    shinyFiles::getVolumes()()
  )

  datatable_options <- list(
    scrollX = TRUE, scrollY = 250, pageLength = 20,
    lengthMenu = list(c(20, 50, 100, -1), c("20", "50", "100", "All"))
  )

  # Controllers ---------------------------------------------------------------

  for (file in list.files(file.path(app_dir, "controllers"),
    pattern = "[.]R$", full.names = TRUE
  )) {
    source(file, local = TRUE)
  }
}
