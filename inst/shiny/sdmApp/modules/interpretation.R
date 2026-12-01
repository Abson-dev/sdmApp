# Shiny module interpreting a fitted model (or an ensemble): response
# curves and permutation importance of the predictors, each with a
# download button. Used inside sdm_model and on the Ensemble page.
#
# The helpers it calls are defined in helpers.R (see sdm_model.R).
# nolint start: object_usage_linter.

# Two tab panels, to be added to the caller's tabsetPanel.
interpretation_tabs <- function(id) {
  ns <- shiny::NS(id)
  list(
    shiny::tabPanel(
      "Variable response",
      shiny::radioButtons(ns("response_type"), "Curves",
        c(
          "Marginal (other predictors at their median)" = "marginal",
          "Partial dependence (averaged over the data)" = "partial"
        )
      ),
      shiny::p(
        class = "text-muted",
        "Partial dependence curves average the predictions over the",
        "observed values of the other predictors: they are more reliable",
        "when predictors are correlated or interact (random forests,",
        "boosted trees)."
      ),
      shiny::radioButtons(ns("response_format"),
        "Select the file type to export", c("png", "pdf"),
        inline = TRUE
      ),
      shiny::downloadButton(ns("download_response"), "Download"),
      shiny::plotOutput(ns("response"))
    ),
    shiny::tabPanel(
      "Variable importance",
      shiny::p(
        "Permutation importance (Thuiller et al. 2009): one minus the",
        "correlation between the model's predictions and its predictions",
        "once the predictor's values are shuffled, averaged over five",
        "shuffles. It is computed the same way for every model, so models",
        "can be compared."
      ),
      shiny::tableOutput(ns("importance_table")),
      shiny::radioButtons(ns("importance_format"),
        "Select the file type to export", c("png", "pdf", "csv"),
        inline = TRUE
      ),
      shiny::downloadButton(ns("download_importance"), "Download"),
      shiny::plotOutput(ns("importance"))
    )
  )
}

# Arguments:
#   model:  reactive returning a fit or an ensemble (or failing with a
#           validation message when there is none yet).
#   label:  used in the names of downloaded files.
interpretation_server <- function(id, model, label) {
  shiny::moduleServer(id, function(input, output, session) {
    response_plot <- shiny::reactive({
      type <- input$response_type
      if (is.null(type)) {
        type <- "marginal"
      }
      plot_response_curves(model(), type)
    })
    output$response <- shiny::renderPlot(response_plot())
    output$download_response <- shiny::downloadHandler(
      filename = function() {
        paste0(label, "_response.", input$response_format)
      },
      content = function(file) {
        save_plot(file, response_plot(), input$response_format)
      }
    )

    importance <- shiny::reactive({
      x <- model()
      shiny::withProgress(
        message = "Computing variable importance",
        sdmApp::sdmApp_importance(x)
      )
    })
    importance_plot <- shiny::reactive({
      plot_variable_importance(model(), importance())
    })
    output$importance_table <- shiny::renderTable(
      {
        imp <- importance()
        imp <- imp[order(-imp$importance), ]
        names(imp) <- c("Predictor", "Importance", "Share (%)")
        imp
      },
      digits = 3
    )
    output$importance <- shiny::renderPlot(importance_plot())
    output$download_importance <- shiny::downloadHandler(
      filename = function() {
        paste0(label, "_importance.", input$importance_format)
      },
      content = function(file) {
        if (input$importance_format == "csv") {
          utils::write.csv(importance(), file, row.names = FALSE)
        } else {
          save_plot(file, importance_plot(), input$importance_format)
        }
      }
    )

    importance
  })
}
# nolint end
