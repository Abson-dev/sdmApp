# Spatial Analysis > Summary: overview of the loaded data.

output$sumlayers <- DT::renderDataTable({
  DT::datatable(env_summary(env()),
    rownames = FALSE, selection = "none", options = datatable_options
  )
})

output$occ_data_select <- DT::renderDataTable({
  req(occ_state$table)
  cols <- c(occ_state$lon, occ_state$lat, occ_state$species)
  DT::datatable(occ_state$table[, cols, drop = FALSE],
    rownames = FALSE, selection = "none", options = datatable_options
  )
})

output$SpeciesTable <- DT::renderDataTable({
  req(occ_state$table)
  cols <- c(occ_state$lon, occ_state$lat, occ_state$species)
  DT::datatable(occ_summary(occ_state$table[, cols, drop = FALSE]),
    rownames = FALSE, selection = "none", options = datatable_options
  )
})

# Spatial thinning of the presences, to reduce sampling bias.
observeEvent(input$thin_run, {
  req(occ_state$table, input$thin_distance)
  thinned <- tryCatch(
    thin_occurrences(
      occ_state$table, occ_state$lon, occ_state$lat, occ_state$species,
      terra::crs(env()), input$thin_distance
    ),
    error = function(e) e
  )
  if (inherits(thinned, "error")) {
    showNotification(conditionMessage(thinned),
      type = "error", duration = NULL
    )
    return()
  }
  n <- attr(thinned, "thinned")
  occ_state$table <- thinned
  occ_state$thin <- c(occ_state$thin, input$thin_distance)
  spatial_state$autocor <- NULL
  spatial_state$blocks <- NULL
  showNotification(sprintf(
    "Removed %d presence%s closer than %s km to another one.",
    n, if (n == 1) "" else "s", input$thin_distance
  ))
})

output$ui_view_species_data <- renderUI({
  occ <- occ_sf()
  n_presence <- sum(occ[[species()]] == 1)
  fluidRow(mainPanel(width = 8, tabsetPanel(
    type = "tabs",
    tabPanel(
      "Environmental data summary",
      p(env_description(env())),
      DT::dataTableOutput("sumlayers")
    ),
    tabPanel(
      "Occurrence data",
      p(sprintf(
        "%d points for '%s': %d presences and %d absences.",
        nrow(occ), species(), n_presence, nrow(occ) - n_presence
      )),
      wellPanel(
        h4("Spatial thinning"),
        p(
          "Remove presences until none is closer than the chosen distance",
          "to another one (Aiello-Lammens et al. 2015), to reduce the",
          "effect of uneven sampling. Absences are kept. Meant for",
          "presence-only records with background points (for example from",
          "GBIF), not for presence/absence surveys. Spatial blocks must be",
          "recomputed afterwards."
        ),
        fluidRow(
          column(6, numericInput("thin_distance", "Minimum distance (km)",
            value = 1, min = 0, step = 0.5
          )),
          column(6, tags$br(), actionButton("thin_run", "Thin presences"))
        )
      ),
      DT::dataTableOutput("occ_data_select")
    ),
    tabPanel(
      "Occurrence data summary",
      DT::dataTableOutput("SpeciesTable")
    )
  )))
})
