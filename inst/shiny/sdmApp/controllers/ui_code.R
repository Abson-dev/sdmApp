# R-Code tab: an R script reproducing the data loading done in the app.

current_code <- reactive({
  lines <- c(
    paste("# Created with sdmApp", utils::packageVersion("sdmApp")),
    "library(sdmApp)",
    ""
  )
  if (!is.null(env_state$paths)) {
    lines <- c(
      lines,
      "# Environmental variables",
      sprintf(
        "env <- terra::rast(c(\n  %s\n))",
        paste(dQuote(env_state$paths, FALSE), collapse = ",\n  ")
      ),
      ""
    )
  }
  src <- env_state$source
  if (!is.null(src) && identical(src$type, "worldclim")) {
    lines <- c(
      lines,
      "# Environmental variables: WorldClim 2.1 bioclimatic variables",
      sprintf(
        paste0(
          "env <- geodata::worldclim_global(var = \"bio\", res = %s, ",
          "path = tempdir())"
        ),
        src$res
      ),
      sprintf(
        "env <- terra::crop(env, terra::ext(%s))",
        paste(deparse(round(src$extent, 4)), collapse = "")
      ),
      "names(env) <- paste0(\"bio\", 1:19)",
      ""
    )
  }
  occ_src <- occ_state$source
  if (!is.null(occ_src) && identical(occ_src$type, "gbif")) {
    lines <- c(
      lines,
      "# Species occurrences: presences from GBIF",
      sprintf(
        paste0(
          "gbif <- rgbif::occ_data(scientificName = %s, ",
          "hasCoordinate = TRUE, limit = %s)"
        ),
        dQuote(occ_src$species, FALSE), occ_src$limit
      ),
      sprintf(
        "# sdmApp then added %s random background points (absences) drawn",
        occ_src$background
      ),
      "# from the raster cells without presence.",
      ""
    )
  }
  if (!is.null(occ_state$path)) {
    lines <- c(
      lines,
      "# Species occurrences",
      if (occurrence_type(occ_state$path) == "text") {
        sprintf(
          "occ <- read.table(%s, header = TRUE, sep = %s, dec = %s)",
          dQuote(occ_state$path, FALSE), dQuote(input$sep, FALSE),
          dQuote(input$dec, FALSE)
        )
      } else {
        reader <- switch(occurrence_type(occ_state$path),
          Excel = "readxl::read_excel",
          SPSS = "haven::read_sav",
          Stata = "haven::read_dta",
          SAS = "haven::read_sas"
        )
        sprintf(
          "occ <- as.data.frame(%s(%s))", reader,
          dQuote(occ_state$path, FALSE)
        )
      },
      sprintf(
        "occ <- sf::st_as_sf(occ, coords = c(%s, %s), crs = terra::crs(env))",
        dQuote(occ_state$lon, FALSE), dQuote(occ_state$lat, FALSE)
      ),
      ""
    )
  }
  if (!is.null(occ_state$thin)) {
    lines <- c(
      lines,
      "# Spatial thinning of the presences",
      sprintf(
        "occ <- sdmApp::sdmApp_thin(occ, distance = %s, column = %s)",
        occ_state$thin, dQuote(occ_state$species, FALSE)
      ),
      ""
    )
  }
  lines
})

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

output$ui_code <- renderUI({
  if (!has_data()) {
    return(no_data_ui())
  }
  fluidRow(
    column(12, h3("View the current generated script"), class = "wb-header"),
    column(12, p(
      "Browse and download the script that loads your data, as a starting",
      "point for reproducing your analysis from the R command line."
    ), class = "wb-header-hint"),
    column(12,
      downloadButton("btn_save_script", "Save script to file",
        class = "btn-primary"
      ),
      align = "center"
    ),
    column(12, tags$br(), uiOutput("current_code"))
  )
})
