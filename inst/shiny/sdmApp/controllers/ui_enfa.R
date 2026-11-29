# Spatial Analysis > Ecological-niche factor analysis (ENFA), computed with
# sdmApp::sdmApp_enfa().

enfa_axis <- reactive({
  if (is.null(input$number_spec)) 2 else as.integer(input$number_spec)
})

enfa_plot <- reactive({
  draw_enfa(yax = enfa_axis())
})

# Coefficients of each predictor on each factor, with the eigenvalues
# (share of the specialization they carry) as a last row.
marg_spec <- reactive({
  e <- enfa()
  rbind(as.data.frame(e$co), Eigenvalue = e$sf)
})

output$enfa_summary <- renderUI({
  e <- enfa()
  tags$ul(
    tags$li(
      "Marginality:", code(round(e$marginality, 3)),
      "(values above 1 mean the species uses conditions clearly different",
      "from the average of the study area)."
    ),
    tags$li(
      "Specialization:", code(round(e$specialization, 3)),
      "(values above 1 mean the species uses a narrower range of",
      "conditions than available)."
    ),
    tags$li(
      "Significant factors (broken-stick rule):", code(e$n_significant),
      "- computed on", e$n_presence_cells, "presence cells."
    )
  )
})

output$enfa_scatter <- renderPlot(enfa_plot())

output$marg <- DT::renderDataTable({
  DT::datatable(round(marg_spec(), 4),
    rownames = TRUE, selection = "none", options = datatable_options
  )
})

output$download_enfa_scatter <- downloadHandler(
  filename = function() paste0("ENFA_Marg_Spec", enfa_axis() - 1, ".png"),
  content = function(file) save_plot(file, enfa_plot())
)

output$download_Marg_Spec <- downloadHandler(
  filename = function() paste0("Marg_Spec_", Sys.Date(), ".csv"),
  content = function(file) utils::write.csv(marg_spec(), file)
)

output$ui_enfa <- renderUI({
  e <- enfa()
  k <- ncol(e$co)
  axes <- stats::setNames(2:k, colnames(e$co)[-1])
  fluidRow(
    column(12, h4("Ecological Niche Factor Analysis"), p(
      "Ecological-niche factor analysis (ENFA, Hirzel et al., 2002) relies",
      "on the concept of the ecological niche. Based on the computation of",
      "two parameters, the marginality and the specialization, ENFA",
      "provides a measure of the realised niche within the available space."
    ), align = "center"),
    mainPanel(width = 8, tabsetPanel(
      type = "tabs",
      tabPanel(
        "ENFA",
        uiOutput("enfa_summary"),
        selectInput("number_spec", "Specialization axis to plot", axes),
        downloadButton("download_enfa_scatter", "Download"),
        plotOutput("enfa_scatter")
      ),
      tabPanel(
        "Marginality and specialization",
        p(
          "Coefficients of the predictors on the marginality (Marg) and",
          "specialization (Spec) factors. Predictors with large absolute",
          "coefficients drive the species' niche."
        ),
        downloadButton("download_Marg_Spec", "Download"),
        DT::dataTableOutput("marg")
      )
    ))
  )
})
