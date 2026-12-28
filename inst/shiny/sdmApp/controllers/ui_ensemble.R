# Modeling > Ensemble: weighted average of the models fitted in this
# session (sdmApp::sdmApp_ensemble() in helpers.R).

# Models fitted so far (a model page that was never run returns NULL).
fitted_models <- reactive({
  fits <- lapply(model_fits, function(f) {
    tryCatch(f(), error = function(e) NULL)
  })
  Filter(Negate(is.null), fits)
})

output$ensemble_predictors <- renderUI({
  fits <- fitted_models()
  req(length(fits) > 0)
  tags$ul(lapply(fits, function(f) {
    tags$li(
      strong(sdm_method_label(f$method)), ":",
      paste(f$predictors, collapse = ", ")
    )
  }))
})

output$ensemble_available <- renderTable(
  {
    fits <- fitted_models()
    validate(need(length(fits) > 0, "No model fitted yet."))
    data.frame(
      Model = vapply(fits, function(f) sdm_method_label(f$method), ""),
      `Mean AUC` = vapply(fits, function(f) mean(f$fold_metrics$auc), 0),
      `Mean TSS` = vapply(fits, function(f) mean(f$fold_metrics$tss), 0),
      `Mean Boyce` = vapply(fits, function(f) {
        mean(f$fold_metrics$boyce, na.rm = TRUE)
      }, 0),
      check.names = FALSE
    )
  },
  digits = 3
)

# Compare models -------------------------------------------------------------

comparison <- reactive({
  fits <- fitted_models()
  validate(need(length(fits) > 0, "No model fitted yet."))
  metric <- if (is.null(input$compare_metric)) "auc" else input$compare_metric
  code_state$compare <- metric
  sdmApp::sdmApp_compare(fits, metric = metric)
})

output$compare_table <- renderTable(
  {
    out <- comparison()
    out$method <- NULL
    names(out) <- c(
      "Model", "AUC", "SD", "TSS", "SD", "Boyce", "SD", "Predictors",
      "Points", "Folds", "Settings"
    )
    out
  },
  digits = 3
)
output$compare_metrics <- renderPlot(plot_fold_metrics(fitted_models()))
output$compare_maps <- renderPlot(plot_model_maps(fitted_models()))

ensemble_result <- button_result(input, "ensemble_run", function() {
  withProgress(message = "Building the ensemble", {
    tryCatch(
      sdmApp::sdmApp_ensemble(fitted_models(),
        weight = input$ensemble_weight, min_auc = input$ensemble_min_auc
      ),
      error = function(e) {
        showNotification(conditionMessage(e), type = "error", duration = NULL)
        NULL
      }
    )
  })
})

ensemble <- ensemble_result$get
observeEvent(restored(), ensemble_result$set(restored()$ensemble),
  priority = 100
)

ready_ensemble <- reactive({
  e <- ensemble()
  validate(need(!is.null(e), "The ensemble could not be built."))
  e
})

output$ensemble_weights <- renderTable(ready_ensemble()$weights, digits = 3)
output$ensemble_metrics <- renderTable(ready_ensemble()$metrics, digits = 3)

ensemble_map <- reactive({
  plot_sdm_map(ready_ensemble(), input$ensemble_map_type)
})
output$ensemble_map <- renderPlot(ensemble_map())
output$download_ensemble <- downloadHandler(
  filename = function() {
    paste0("ensemble_", input$ensemble_map_type, ".", input$ensemble_format)
  },
  content = function(file) {
    if (input$ensemble_format == "tif") {
      terra::writeRaster(
        sdm_map_raster(ready_ensemble(), input$ensemble_map_type), file,
        overwrite = TRUE
      )
    } else {
      save_plot(file, ensemble_map(), input$ensemble_format)
    }
  }
)

interpretation_server("ensemble_interpretation", ready_ensemble, "ensemble")
projection_server("ensemble_projection", ready_ensemble, future_env,
  "ensemble",
  restored = restored, on_project = function() record_projection("ensemble")
)

output$ui_ensemble <- renderUI({
  tagList(
    fluidRow(
      column(12, h3("Ensemble of models"), class = "wb-header"),
      column(12, p(
        "Combine the models fitted in the other pages into a weighted",
        "average (Araujo and New, 2007). Each model's map is rescaled to",
        "[0, 1] and weighted by its mean cross-validated AUC or TSS. The",
        "ensemble is evaluated on the weighted average of the models'",
        "out-of-fold predictions."
      ), class = "wb-header-hint")
    ),
    sidebarPanel(
      width = 4,
      h4("Fitted models"),
      div(style = "overflow-x: auto;", tableOutput("ensemble_available")),
      uiOutput("ensemble_predictors"),
      radioButtons(
        "ensemble_weight", "Weights",
        c("Mean AUC" = "auc", "Mean TSS" = "tss", "Equal" = "equal")
      ),
      numericInput("ensemble_min_auc", "Leave out models with mean AUC below",
        value = 0.7, min = 0, max = 1, step = 0.05
      ),
      actionButton("ensemble_run", "Build ensemble", class = "btn-primary")
    ),
    mainPanel(width = 8, do.call(tabsetPanel, c(
      list(type = "tabs"),
      list(tabPanel(
        "Compare models",
        p(
          "The models fitted in the other pages, side by side. They are",
          "compared fairly only when fitted on the same points and folds."
        ),
        selectInput("compare_metric", "Order by",
          c("Mean AUC" = "auc", "Mean TSS" = "tss", "Mean Boyce" = "boyce")
        ),
        div(style = "overflow-x: auto;", tableOutput("compare_table")),
        h4("Metrics of every cross-validation fold"),
        plotOutput("compare_metrics"),
        h4("Suitability maps (each rescaled to 0-1)"),
        plotOutput("compare_maps", height = "500px")
      )),
      list(tabPanel(
        "Map",
        selectInput("ensemble_map_type", NULL, ensemble_map_choices),
        radioButtons("ensemble_format", "Select the file type to export",
          c("png", "pdf", "tif"),
          inline = TRUE
        ),
        downloadButton("download_ensemble", "Download"),
        plotOutput("ensemble_map")
      )),
      list(tabPanel(
        "Weights and evaluation",
        h4("Weights"),
        tableOutput("ensemble_weights"),
        h4("Out-of-fold evaluation"),
        tableOutput("ensemble_metrics")
      )),
      interpretation_tabs("ensemble_interpretation"),
      list(tabPanel("Projection", projection_ui("ensemble_projection")))
    )))
  )
})
