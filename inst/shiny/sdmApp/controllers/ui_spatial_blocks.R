# Spatial Analysis > Cross-validation folds: spatial blocks
# (blockCV::cv_spatial) or environmental clusters (blockCV::cv_cluster).
# The folds can then be used to cross-validate the models.

# "spatial" (the default) or "cluster".
fold_method <- reactive({
  if (identical(input$fold_method, "cluster")) "cluster" else "spatial"
})

observeEvent(input$block_button, {
  method <- fold_method()
  if (method == "spatial") {
    req(input$block_size > 0)
  }
  # blockCV draws random numbers (block allocation, k-means starts).
  set.seed(1994)
  result <- tryCatch(
    withProgress(
      message = if (method == "spatial") {
        "Spatial blocking"
      } else {
        "Environmental clustering"
      },
      if (method == "spatial") {
        blockCV::cv_spatial(
          x = occ_sf(), column = species(), r = env(),
          size = input$block_size, k = input$number_fold,
          selection = input$allocation_fold, iteration = 100,
          biomod2 = FALSE, plot = FALSE, progress = FALSE, report = FALSE
        )
      } else {
        sdmApp::sdmApp_cluster_folds(occ_sf(), env(), species(),
          k = input$number_fold
        )
      }
    ),
    error = function(e) e
  )
  if (inherits(result, "error")) {
    showNotification(
      paste("Creating the folds failed:", conditionMessage(result)),
      type = "error", duration = NULL
    )
    return()
  }
  attr(result, "settings") <- if (method == "spatial") {
    list(
      type = "spatial", size = input$block_size, k = input$number_fold,
      selection = input$allocation_fold
    )
  } else {
    list(type = "cluster", k = input$number_fold)
  }
  spatial_state$blocks <- result
  if (isTRUE(result$dropped > 0)) {
    showNotification(
      sprintf(
        paste(
          "%d points have no predictor values (for example on coasts):",
          "they were left out of the folds and of the models."
        ),
        result$dropped
      ),
      type = "warning", duration = 10
    )
  }
  updateSliderInput(session, "test_fold", max = input$number_fold, value = 1)
})

blocks <- reactive({
  req(spatial_state$blocks)
})

output$sp_block <- renderPlot({
  blockCV::cv_plot(cv = blocks(), x = occ_sf(), r = env())
})

output$test_train_plot <- renderPlot({
  req(input$test_fold <= length(blocks()$folds_list))
  sdmApp::sdmApp_fold_Explorer(blocks(), env(), occ_sf(), input$test_fold)
})

output$sum_fold <- DT::renderDataTable({
  DT::datatable(fold_summary(blocks()),
    rownames = FALSE, selection = "none", options = datatable_options
  )
})

output$folds_status <- renderUI({
  b <- spatial_state$blocks
  if (is.null(b)) {
    return(p("No folds yet."))
  }
  s <- attr(b, "settings")
  p(strong("Current folds:"), if (identical(s$type, "cluster")) {
    sprintf("%d environmental clusters.", s$k)
  } else {
    sprintf("%d folds of spatial blocks of %s m.", s$k, s$size)
  })
})

output$ui_spatial_blocks <- renderUI({
  default_size <- isolate({
    ac <- spatial_state$autocor
    if (is.null(ac)) NA else round(ac$range)
  })
  fluidRow(
    column(12, h4("Cross-validation folds"), p(
      "Folds that test how well models transfer: to new places (spatial",
      "blocks) or to new environmental conditions (environmental clusters).",
      "They are used in the Modeling tab ('Blocks from the Spatial Analysis",
      "tab' cross-validation)."
    ), align = "center"),
    mainPanel(width = 8, tabsetPanel(
      type = "tabs",
      tabPanel(
        "Folds",
        radioButtons("fold_method", "Kind of folds",
          c(
            "Spatial blocks (Valavi et al. 2019)" = "spatial",
            "Environmental clusters (k-means on the predictors)" = "cluster"
          ),
          selected = isolate(fold_method())
        ),
        sliderInput("number_fold", "Folds", min = 2, max = 20, value = 5),
        conditionalPanel(
          "input.fold_method != 'cluster'",
          numericInput("block_size",
            "Block size (metres; defaults to the autocorrelation range)",
            value = default_size, min = 1
          ),
          selectInput(
            "allocation_fold", "Allocation of blocks to folds",
            c("random", "systematic")
          )
        ),
        conditionalPanel(
          "input.fold_method == 'cluster'",
          p(
            "Points are grouped by k-means clustering of their (scaled)",
            "predictor values, so that each test fold holds environmental",
            "conditions the model was not fitted on, as when projecting to",
            "a future climate (Roberts et al. 2017)."
          )
        ),
        actionButton("block_button", "Apply", class = "btn-primary"),
        uiOutput("folds_status"),
        plotOutput("sp_block"),
        sliderInput("test_fold", "Fold to show as the test set",
          min = 1, max = 5, value = 1, step = 1, ticks = FALSE
        ),
        plotOutput("test_train_plot")
      ),
      tabPanel(
        "Fold summary",
        p("test_percent is the share of the points used for testing."),
        DT::dataTableOutput("sum_fold")
      )
    ))
  )
})
