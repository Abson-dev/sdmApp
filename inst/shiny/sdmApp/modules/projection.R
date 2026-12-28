# Shiny module projecting a fitted model (or an ensemble) onto the
# projection layers loaded in the Data Upload tab, for example a future
# climate scenario. Used inside sdm_model and on the Ensemble page.
#
# The helpers it calls are defined in helpers.R (see sdm_model.R).
# nolint start: object_usage_linter.

projection_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::p(
      "Project the model onto the projection layers loaded in the Data",
      "Upload tab (for example a future climate scenario). They must hold",
      "the predictors under the same names. Cells with negative MESS values",
      "lie outside the conditions used to fit the model: predictions there",
      "are extrapolations. The uncertainty map shows where the fold models",
      "(or the models of an ensemble) disagree."
    ),
    shiny::uiOutput(ns("status")),
    shiny::actionButton(ns("run"), "Project", class = "btn-primary"),
    shiny::uiOutput(ns("choices")),
    shiny::tableOutput(ns("summary")),
    shiny::radioButtons(ns("format"), "Select the file type to export",
      c("png", "pdf", "tif"),
      inline = TRUE
    ),
    shiny::downloadButton(ns("download"), "Download"),
    shiny::plotOutput(ns("map"))
  )
}

# Arguments:
#   model:       reactive returning a fit or an ensemble (or failing with a
#                validation message when there is none yet).
#   future_env:  reactive returning the projection SpatRaster, or NULL.
#   label:       used in the names of downloaded files.
#   restored:    reactive changing when a session file is opened, which
#                discards the projection.
#   on_project:  function called after each successful projection.
projection_server <- function(id, model, future_env, label,
                              restored = function() NULL,
                              on_project = function() NULL) {
  shiny::moduleServer(id, function(input, output, session) {
    output$status <- shiny::renderUI({
      if (is.null(future_env())) {
        shiny::p(
          class = "text-danger",
          "No projection layers yet: load or download them in the Data",
          "Upload tab."
        )
      }
    })

    projection_result <- button_result(input, "run", function() {
      shiny::validate(shiny::need(
        !is.null(future_env()), "Load projection layers first."
      ))
      x <- model()
      out <- shiny::withProgress(message = "Projecting", {
        tryCatch(sdmApp::sdmApp_project(x, future_env()), error = function(e) {
          shiny::showNotification(
            paste("Projection failed:", conditionMessage(e)),
            type = "error", duration = NULL
          )
          NULL
        })
      })
      if (!is.null(out)) on_project()
      out
    })

    projection <- projection_result$get
    shiny::observeEvent(restored(), projection_result$set(NULL),
      priority = 100
    )

    ready <- shiny::reactive({
      p <- projection()
      shiny::validate(shiny::need(!is.null(p), "The projection failed."))
      p
    })

    output$choices <- shiny::renderUI({
      choices <- projection_choices(ready())
      shiny::selectInput(session$ns("which"), "Map", choices)
    })

    output$summary <- shiny::renderTable(
      {
        p <- ready()
        out <- rbind(
          if (!is.null(p$range_summary)) p$range_summary,
          data.frame(
            Measure = "Area with novel conditions (MESS < 0, %)",
            Value = p$novel_percent
          )
        )
        out$Value <- format(out$Value,
          drop0trailing = TRUE, trim = TRUE, scientific = FALSE,
          big.mark = ","
        )
        out
      },
      align = "lr"
    )

    map_plot <- shiny::reactive({
      shiny::req(input$which)
      plot_projection(ready(), input$which)
    })
    output$map <- shiny::renderPlot(map_plot())

    output$download <- shiny::downloadHandler(
      filename = function() {
        paste0(label, "_projection_", input$which, ".", input$format)
      },
      content = function(file) {
        if (input$format == "tif") {
          terra::writeRaster(ready()[[input$which]], file, overwrite = TRUE)
        } else {
          save_plot(file, map_plot(), input$format)
        }
      }
    )

    projection
  })
}
# nolint end
