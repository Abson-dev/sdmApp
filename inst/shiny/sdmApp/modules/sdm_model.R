# Shiny module for one species distribution modelling method.
#
# The same module serves every method of sdmApp::sdmApp_methods(): it lets
# the user pick predictors and a cross-validation scheme, fits the model
# with sdmApp::sdmApp_fit() and shows the maps, the cross-validation
# metrics (AUC, TSS and Boyce index for every fold), evaluation plots,
# response curves,
# permutation importance of the predictors and projections, each with a
# download button.
#
# The helpers it calls (sdm_method_label(), plot_sdm_map(), ...) are defined
# in helpers.R and sourced into the same environment by global.R, which lintr
# cannot see when it checks this file on its own.
# nolint start: object_usage_linter.

map_choices <- c(
  "Occurrence map" = "probability",
  "Occurrence map (Presence/Absence)" = "presence_absence",
  "Occurrence map (Presence)" = "presence_probability",
  "Uncertainty (SD across folds)" = "uncertainty"
)

ensemble_map_choices <- c(
  map_choices[1:3],
  "Uncertainty (SD across models)" = "uncertainty",
  "Agreement between models" = "agreement"
)

# Methods with settings that sdmApp::sdmApp_tune() can compare.
is_tunable <- function(method) {
  !inherits(
    try(sdmApp::sdmApp_tuning_grid(method), silent = TRUE), "try-error"
  )
}

tuning_tab <- function(ns) {
  shiny::tabPanel(
    "Tuning",
    shiny::p(
      "Compare settings of the method (for example its regularization or",
      "complexity) by cross-validation, with the predictors and folds",
      "chosen for the model, then fit the model with the best ones.",
      "Default settings can over- or under-fit."
    ),
    shiny::selectInput(ns("tune_metric"), "Choose the best settings by",
      c("Mean AUC" = "auc", "Mean TSS" = "tss", "Mean Boyce index" = "boyce")
    ),
    shiny::actionButton(ns("tune"), "Compare settings", class = "btn-primary"),
    shiny::tags$br(), shiny::tags$br(),
    shiny::radioButtons(ns("use_tuned"), "Settings used when fitting",
      c("Defaults" = "default", "Best settings found here" = "tuned"),
      selected = "tuned"
    ),
    shiny::uiOutput(ns("tune_best")),
    shiny::div(
      style = "overflow-x: auto;",
      shiny::tableOutput(ns("tune_results"))
    )
  )
}

# `fit` is the current model of the page, if any: the page then opens with
# its settings.
sdm_model_ui <- function(id, method, layer_names, fit = NULL) {
  ns <- shiny::NS(id)
  settings <- fit$settings
  spatial <- isTRUE(settings$spatial)
  k <- if (is.null(settings) || spatial) 5 else settings$k
  info <- sdmApp::sdmApp_methods()[sdmApp::sdmApp_methods()$id == method, ]

  tabs <- list(
    shiny::tabPanel(
      "Species predictors",
      shiny::selectInput(ns("predictors"),
        "Please select the species predictors",
        layer_names,
        selected = intersect(fit$predictors, layer_names),
        multiple = TRUE, selectize = TRUE
      ),
      shiny::actionButton(ns("run"), paste("Apply", info$label),
        class = "btn-primary"
      ),
      shiny::p(
        "The ENFA plot below can help you choose predictors that",
        "contribute to the species' marginality and specialization."
      ),
      shiny::plotOutput(ns("enfa"))
    ),
    shiny::tabPanel(
      "Map",
      shiny::selectInput(ns("map_type"), NULL, map_choices),
      shiny::radioButtons(ns("map_format"), "Select the file type to export",
        c("png", "pdf", "tif"),
        inline = TRUE
      ),
      shiny::downloadButton(ns("download_map"), "Download"),
      shiny::plotOutput(ns("map"))
    ),
    shiny::tabPanel(
      "Model evaluation",
      shiny::h4("Cross-validation"),
      shiny::p(
        "Each fold is evaluated on the points left out of it: AUC, maximum",
        "true skill statistic (TSS) and continuous Boyce index (presence",
        "only). The maps use a model fitted on all the data, with the",
        "threshold maximising the TSS of the pooled out-of-fold predictions."
      ),
      shiny::tableOutput(ns("metrics_summary")),
      shiny::p(
        class = "text-muted",
        "Sorting bias (Hijmans 2012): mean distance from the test presences",
        "to the nearest training presence, divided by that of the test",
        "absences. Well below 1, test presences lie much closer to the",
        "training data than test absences and the AUC is inflated: use",
        "spatial blocks or environmental folds."
      ),
      shiny::tableOutput(ns("fold_metrics")),
      shiny::downloadButton(ns("download_metrics"), "Download metrics (csv)"),
      shiny::h4("Evaluation plots (pooled out-of-fold predictions)"),
      shiny::selectInput(
        ns("evaluation_type"),
        "Please select the metric to evaluate the model",
        evaluation_types()
      ),
      shiny::radioButtons(ns("evaluation_format"),
        "Select the file type to export", c("png", "pdf"),
        inline = TRUE
      ),
      shiny::downloadButton(ns("download_evaluation"), "Download"),
      shiny::plotOutput(ns("evaluation")),
      shiny::h4("Significance (null models)"),
      shiny::p(
        "Is the model better than chance? The presence/absence labels are",
        "shuffled and the model cross-validated again, many times, with",
        "the same settings and folds (Raes and ter Steege 2007). The",
        "p-value is the share of these null models scoring at least as",
        "well as the model."
      ),
      shiny::numericInput(ns("null_n"), "Number of null models",
        value = 99, min = 9, max = 999, step = 10
      ),
      shiny::actionButton(ns("null_run"), "Test significance"),
      shiny::tableOutput(ns("null_summary")),
      shiny::plotOutput(ns("null_plot"))
    ),
    shiny::tabPanel("Projection", projection_ui(ns("projection")))
  )
  tabs <- append(tabs, interpretation_tabs(ns("interpretation")), after = 3)
  if (is_tunable(method)) {
    tabs <- append(tabs, list(tuning_tab(ns)), after = 1)
  }

  shiny::tagList(
    shiny::fluidRow(
      shiny::column(12, shiny::h3(info$label), class = "wb-header"),
      shiny::column(12, shiny::p(
        "Choose the species predictors (for example with the help of the",
        "ENFA) and a cross-validation scheme, then fit the model."
      ), class = "wb-header-hint")
    ),
    shiny::sidebarPanel(
      width = 4,
      shiny::radioButtons(
        ns("cv"), "Cross-validation",
        c(
          "Random k-fold" = "random",
          "Blocks from the Spatial Analysis tab (spatial or environmental)" =
            "spatial"
        ),
        selected = if (spatial) "spatial" else "random"
      ),
      shiny::conditionalPanel(
        condition = sprintf("input['%s'] == 'random'", ns("cv")),
        shiny::sliderInput(ns("k"), "Number of folds",
          min = 2, max = 20, value = k
        )
      ),
      shiny::uiOutput(ns("cv_status")),
      if ("balanced" %in% names(sdmApp:::default_params(method))) {
        shiny::checkboxInput(ns("balanced"),
          paste(
            "Weight presences and absences equally (recommended with",
            "background points)"
          ),
          value = isTRUE(settings$params$balanced)
        )
      }
    ),
    shiny::mainPanel(
      width = 8,
      do.call(shiny::tabsetPanel, c(list(type = "tabs"), tabs))
    )
  )
}

# Arguments:
#   env:          reactive returning the SpatRaster of all predictors.
#   occ:          reactive returning the occurrence sf object.
#   species:      reactive returning the species column name.
#   spatial_cv:   reactive returning a blockCV cv_spatial object or NULL.
#   draw_enfa:    function returning the ENFA biplot (a ggplot).
#   future_env:   reactive returning the projection SpatRaster, or NULL.
#   on_project:   function called after each successful projection.
#   restored:     reactive returning the content of a session file just opened
#                 (its `fits` replace the model of the page), or NULL.
#   on_null:      function called with the number of null models after a
#                 significance test.
sdm_model_server <- function(id, method, env, occ, species, spatial_cv,
                             draw_enfa, future_env,
                             restored = function() NULL,
                             on_project = function() NULL,
                             on_null = function(n) NULL) {
  shiny::moduleServer(id, function(input, output, session) {
    output$enfa <- shiny::renderPlot({
      draw_enfa()
    })

    output$cv_status <- shiny::renderUI({
      if (input$cv == "spatial" && is.null(spatial_cv())) {
        shiny::p(
          class = "text-danger",
          "No folds yet: create them in Spatial Analysis > Cross-validation",
          "folds first."
        )
      }
    })

    tuning_result <- button_result(input, "tune", function() {
      shiny::validate(
        shiny::need(
          length(input$predictors) > 0, "Choose species predictors first!"
        ),
        shiny::need(
          input$cv == "random" || !is.null(spatial_cv()),
          "Create the cross-validation folds first, or choose random k-fold."
        )
      )
      fold_ids <- if (input$cv == "spatial") spatial_cv()$folds_ids else NULL
      shiny::withProgress(message = "Comparing settings", {
        tryCatch(
          sdmApp::sdmApp_tune(env()[[input$predictors]], occ(), species(),
            method = method, k = input$k, fold_ids = fold_ids,
            metric = input$tune_metric,
            cores = app_cores(method, nrow(sdmApp::sdmApp_tuning_grid(
              method, length(input$predictors)
            )))
          ),
          error = function(e) {
            shiny::showNotification(
              paste("Tuning failed:", conditionMessage(e)),
              type = "error", duration = NULL
            )
            NULL
          }
        )
      })
    })

    tuning <- tuning_result$get

    tuned <- shiny::reactive({
      tryCatch(tuning(), error = function(e) NULL)
    })

    output$tune_results <- shiny::renderTable(
      {
        t <- tuning()
        shiny::validate(shiny::need(!is.null(t), "Tuning failed."))
        t$results
      },
      digits = 3
    )
    output$tune_best <- shiny::renderUI({
      t <- tuned()
      if (is.null(t)) {
        return(shiny::p("No settings compared yet: the defaults are used."))
      }
      best <- vapply(t$best, format, "")
      shiny::p(
        shiny::strong("Best settings:"),
        paste(names(best), best, sep = " = ", collapse = ", ")
      )
    })

    fit_result <- button_result(input, "run", function() {
      shiny::validate(
        shiny::need(
          length(input$predictors) > 0, "Choose species predictors first!"
        ),
        shiny::need(
          input$cv == "random" || !is.null(spatial_cv()),
          "Create the cross-validation folds first, or choose random k-fold."
        )
      )
      fold_ids <- if (input$cv == "spatial") spatial_cv()$folds_ids else NULL
      label <- sdm_method_label(method)
      t <- shiny::isolate(tuned())
      use_tuned <- !is.null(t) && identical(input$use_tuned, "tuned")
      params <- if (use_tuned) t$best else list()
      if (isTRUE(input$balanced)) {
        params$balanced <- TRUE
      }
      shiny::withProgress(message = paste("Fitting", label), {
        tryCatch(
          {
            f <- sdmApp::sdmApp_fit(env()[[input$predictors]], occ(),
              species(),
              method = method, k = input$k, fold_ids = fold_ids,
              params = params
            )
            # For the R-Code tab: how the settings were chosen.
            if (use_tuned) {
              f$settings$tuning <- list(
                metric = t$metric, predictors = input$predictors
              )
            }
            f
          },
          error = function(e) {
            shiny::showNotification(
              paste("Model fitting failed:", conditionMessage(e)),
              type = "error", duration = NULL
            )
            NULL
          }
        )
      })
    })

    fit <- fit_result$get

    ready_fit <- shiny::reactive({
      f <- fit()
      shiny::validate(
        shiny::need(!is.null(f), "The model could not be fitted.")
      )
      f
    })

    map_plot <- shiny::reactive(plot_sdm_map(ready_fit(), input$map_type))
    output$map <- shiny::renderPlot(map_plot())
    output$download_map <- shiny::downloadHandler(
      filename = function() {
        paste0(method, "_", input$map_type, ".", input$map_format)
      },
      content = function(file) {
        if (input$map_format == "tif") {
          terra::writeRaster(sdm_map_raster(ready_fit(), input$map_type), file,
            overwrite = TRUE
          )
        } else {
          save_plot(file, map_plot(), input$map_format)
        }
      }
    )

    output$metrics_summary <- shiny::renderTable(
      metrics_summary(ready_fit()$fold_metrics),
      digits = 3
    )
    output$fold_metrics <- shiny::renderTable(
      {
        f <- ready_fit()
        m <- f$fold_metrics
        ssb <- tryCatch(sdmApp::sdmApp_ssb(f), error = function(e) NULL)
        m$ssb <- if (is.null(ssb)) NA else ssb$ssb[match(m$fold, ssb$fold)]
        names(m) <- c(
          "Fold", "Test presences", "Test absences", "AUC", "TSS", "Boyce",
          "Sorting bias"
        )
        m
      },
      digits = 3
    )
    output$download_metrics <- shiny::downloadHandler(
      filename = function() paste0(method, "_cross_validation.csv"),
      content = function(file) {
        utils::write.csv(ready_fit()$fold_metrics, file, row.names = FALSE)
      }
    )
    output$evaluation <- shiny::renderPlot({
      plot_evaluation(ready_fit(), input$evaluation_type)
    })
    output$download_evaluation <- shiny::downloadHandler(
      filename = function() {
        paste0(method, "_", input$evaluation_type, ".", input$evaluation_format)
      },
      content = function(file) {
        f <- ready_fit()
        save_plot(file, function() plot_evaluation(f, input$evaluation_type),
          type = input$evaluation_format
        )
      }
    )

    interpretation_server("interpretation", ready_fit, method)

    projection_server("projection", ready_fit, future_env, method,
      restored = restored, on_project = on_project
    )

    null_result <- button_result(input, "null_run", function() {
      f <- ready_fit()
      n <- input$null_n
      out <- shiny::withProgress(message = "Fitting null models", {
        cores <- app_cores(method, n)
        tryCatch(sdmApp::sdmApp_null(f, n, cores = cores), error = function(e) {
          shiny::showNotification(
            paste("The significance test failed:", conditionMessage(e)),
            type = "error", duration = NULL
          )
          NULL
        })
      })
      if (!is.null(out)) on_null(n)
      out
    })
    # Before the outputs (higher priority), so that they show the restored
    # model.
    shiny::observeEvent(restored(), priority = 100, {
      fit_result$set(restored()$fits[[method]])
      tuning_result$set(NULL)
      null_result$set(NULL)
    })
    ready_null <- shiny::reactive({
      x <- null_result$get()
      shiny::validate(shiny::need(!is.null(x), "The test failed."))
      x
    })
    output$null_summary <- shiny::renderTable(
      {
        s <- ready_null()$summary
        s$metric <- c(auc = "AUC", tss = "TSS", boyce = "Boyce index")[
          s$metric
        ]
        names(s) <- c(
          "Metric", "Model", "Null mean", "Null SD", "z", "p-value",
          "Null models"
        )
        s
      },
      digits = 3
    )
    output$null_plot <- shiny::renderPlot(plot_null(ready_null()))

    fit
  })
}
# nolint end
