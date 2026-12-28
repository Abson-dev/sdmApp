# R-Code tab: an R script reproducing every step of the analysis done in
# the interface, written by analysis_script() (helpers.R) with the exported
# functions of sdmApp.

# What was done so far, as a plain list for analysis_script().
analysis_steps <- reactive({
  fits <- Filter(Negate(is.null), lapply(model_fits, function(f) {
    tryCatch(f(), error = function(e) NULL)
  }))
  ens <- tryCatch(ensemble(), error = function(e) NULL)
  blocks <- spatial_state$blocks
  autocor <- spatial_state$autocor
  occ <- occ_state$source
  if (!is.null(occ_state$species)) {
    occ <- c(occ, list(
      path = occ_state$path, lon = occ_state$lon, lat = occ_state$lat,
      species = occ_state$species
    ))
  }
  env <- env_state$source
  if (is.null(env) && !is.null(env_state$paths)) {
    env <- list(type = "files")
  }
  if (!is.null(env)) {
    env$paths <- env_state$paths
  }
  list(
    version = as.character(utils::packageVersion("sdmApp")),
    date = format(Sys.Date()),
    env = env,
    occ = occ,
    thin = occ_state$thin,
    future = if (!is.null(env_state$future)) env_state$future_source,
    correlation = code_state$correlation,
    vif = code_state$vif,
    enfa = code_state$enfa,
    autocor = if (!is.null(autocor)) attr(autocor, "layers"),
    blocks = if (!is.null(blocks)) attr(blocks, "settings"),
    models = lapply(fits, function(f) {
      n_now <- tryCatch(nrow(occ_sf()), error = function(e) NA)
      c(
        list(
          method = f$method, predictors = f$predictors,
          stale = !identical(f$settings$n_points, n_now),
          null_n = code_state$nulls[[f$method]]
        ),
        f$settings
      )
    }),
    compare = code_state$compare,
    ensemble = if (!is.null(ens)) ens$settings,
    projections = intersect(
      code_state$projections, c(vapply(fits, `[[`, "", "method"), "ensemble")
    )
  )
})

current_code <- reactive(analysis_script(analysis_steps()))

# Checklist of the steps included in the script.
steps_done <- reactive({
  s <- analysis_steps()
  model_names <- vapply(s$models, function(m) sdm_method_label(m$method), "")
  data.frame(
    Step = c(
      "Environmental variables", "Species occurrences", "Spatial thinning",
      "Projection layers", "Correlation and VIF", "ENFA",
      "Spatial autocorrelation", "Cross-validation folds", "Models",
      "Ensemble",
      "Projections"
    ),
    Included = c(
      !is.null(s$env), !is.null(s$occ), length(s$thin) > 0,
      !is.null(s$future), isTRUE(s$correlation) || !is.null(s$vif),
      isTRUE(s$enfa), !is.null(s$autocor), !is.null(s$blocks),
      length(s$models) > 0, !is.null(s$ensemble),
      length(s$projections) > 0 && !is.null(s$future)
    ),
    Details = c(
      switch(s$env$type %||% "files",
        worldclim = "WorldClim",
        example = "example data",
        "files"
      ),
      switch(s$occ$type %||% "file",
        gbif = "GBIF",
        example = "example data",
        "file"
      ),
      paste(s$thin, collapse = ", then "),
      if (!is.null(s$future)) s$future$type else "",
      if (!is.null(s$vif)) paste("VIF threshold", s$vif) else "",
      "", paste(s$autocor, collapse = ", "),
      if (is.null(s$blocks)) {
        ""
      } else if (identical(s$blocks$type, "cluster")) {
        sprintf("%s environmental clusters", s$blocks$k)
      } else {
        sprintf("%s m blocks, %s folds", s$blocks$size, s$blocks$k)
      },
      paste(model_names, collapse = ", "),
      if (!is.null(s$ensemble)) s$ensemble$weight else "",
      paste(s$projections, collapse = ", ")
    )
  )
})

output$code_steps <- renderTable(
  {
    d <- steps_done()
    d$Included <- ifelse(d$Included, "✓", "")
    d$Details[d$Included == ""] <- ""
    d
  },
  sanitize.text.function = identity
)

output$current_code <- renderUI({
  HTML(paste0(
    "<pre class='r'><code class='r' id='codeout'>",
    paste(highr::hi_html(current_code()), collapse = "\n"),
    "</code></pre>"
  ))
})

output$btn_save_script <- downloadHandler(
  filename = function() "sdmApp_script.R",
  content = function(file) writeLines(current_code(), file)
)

# ODMAP protocol, for publications: read from the models, and completed with
# what the interface knows of the data.
odmap_table <- reactive({
  steps <- analysis_steps()
  ens <- tryCatch(ensemble(), error = function(e) NULL)
  fits <- fitted_models()
  x <- if (!is.null(ens)) ens else fits
  # The projection of the ensemble or of the only model, when it was done.
  name <- if (!is.null(ens)) "ensemble" else fits[[1]]$method
  projected <- (!is.null(ens) || length(fits) == 1L) &&
    name %in% steps$projections && !is.null(future_env())
  projection <- if (projected) {
    sdmApp::sdmApp_project(if (is.null(ens)) fits[[1]] else ens, future_env())
  }
  sdmApp::sdmApp_odmap(x, projection, info = odmap_info(steps, projected))
})

output$btn_odmap <- downloadHandler(
  filename = function() paste0("ODMAP_sdmApp_", Sys.Date(), ".csv"),
  content = function(file) {
    withProgress(
      message = "Writing the ODMAP protocol",
      utils::write.csv(odmap_table()[, 1:4], file, row.names = FALSE)
    )
  }
)

output$odmap_button <- renderUI({
  if (length(fitted_models()) == 0) {
    return(p(
      class = "text-muted",
      "Fit a model to download its ODMAP protocol."
    ))
  }
  tagList(
    downloadButton("btn_odmap", "Download ODMAP protocol (CSV)"),
    p(
      class = "text-muted",
      "The standard description of distribution models for publications",
      "(Zurell et al. 2020), started from your analysis. Complete the empty",
      "elements in a spreadsheet, or import the file in the ODMAP web",
      "application, and check the others."
    )
  )
})

# HTML report: the script run again, with its results and maps.
output$btn_report <- downloadHandler(
  filename = function() paste0("sdmApp_report_", Sys.Date(), ".html"),
  content = function(file) {
    withProgress(message = "Running the analysis for the report", {
      tryCatch(
        render_report(report_script(analysis_steps()), file),
        error = function(e) {
          showNotification(
            paste("The report could not be created:", conditionMessage(e)),
            type = "error", duration = NULL
          )
          stop(e)
        }
      )
    })
  }
)

output$ui_code <- renderUI({
  if (!has_data()) {
    return(no_data_ui())
  }
  fluidRow(
    column(12, h3("R script of your analysis"), class = "wb-header"),
    column(12, p(
      "Every step you run in the interface is added to this script, with",
      "the same settings and random seeds, so that running it in R gives",
      "the same results. Run more steps (correlation, ENFA, spatial",
      "blocking, models, ensemble, projections) to complete it."
    ), class = "wb-header-hint"),
    column(
      4,
      h4("Steps in the script"),
      tableOutput("code_steps"),
      downloadButton("btn_save_script", "Save script to file",
        class = "btn-primary"
      ),
      tags$br(), tags$br(),
      downloadButton("btn_report", "Download report (HTML)"),
      p(
        class = "text-muted",
        "The report runs the script again and shows every result and map:",
        "it can take as long as the analysis itself."
      ),
      uiOutput("odmap_button")
    ),
    column(8, uiOutput("current_code"))
  )
})
