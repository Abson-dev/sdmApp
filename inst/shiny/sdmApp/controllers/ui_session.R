# Saving the analysis to a file and opening it later (Data Upload tab).
#
# This file is sourced in the server function, whose objects lintr cannot see.
# nolint start: object_usage_linter.

# Everything needed to continue: the data, the steps done, the folds, the
# models and the ensemble. Projections, tuning tables and significance
# tests are run again when needed.
session_content <- function() {
  fits <- lapply(model_fits, function(f) {
    tryCatch(f(), error = function(e) NULL)
  })
  list(
    env = reactiveValuesToList(env_state),
    occ = reactiveValuesToList(occ_state),
    spatial = reactiveValuesToList(spatial_state),
    code = reactiveValuesToList(code_state),
    fits = Filter(Negate(is.null), fits),
    ensemble = tryCatch(ensemble(), error = function(e) NULL)
  )
}

open_session <- function(path) {
  content <- tryCatch(
    withProgress(message = "Opening the session", read_session(path)),
    error = function(e) {
      showNotification(conditionMessage(e), type = "error", duration = NULL)
      NULL
    }
  )
  if (is.null(content)) {
    return(invisible(FALSE))
  }
  states <- list(
    env = env_state, occ = occ_state, spatial = spatial_state,
    code = code_state
  )
  for (s in names(states)) {
    state <- states[[s]]
    for (n in isolate(names(state))) {
      state[[n]] <- content[[s]][[n]]
    }
  }
  # The pages of the models and of the ensemble take their results from here.
  restored(content[c("fits", "ensemble")])
  updateSelectInput(session, "layer", choices = names(content$env$env))
  showNotification(
    sprintf(
      "Session opened: %d layers, %d occurrences and %d fitted model%s.",
      length(names(content$env$env)), NROW(content$occ$table),
      length(content$fits), if (length(content$fits) == 1) "" else "s"
    ),
    type = "message", duration = 10
  )
  invisible(TRUE)
}

output$save_session <- downloadHandler(
  filename = function() paste0("sdmApp_session_", Sys.Date(), ".rds"),
  content = function(file) {
    withProgress(
      message = "Saving the session",
      write_session(session_content(), file)
    )
  }
)

if (can_open_sessions()) {
  shinyFiles::shinyFileChoose(input, "session_file",
    session = session,
    roots = file_roots, filetypes = "rds"
  )
  observeEvent(input$session_file, {
    req(is.list(input$session_file))
    path <- shinyFiles::parseFilePaths(file_roots, input$session_file)$datapath
    req(length(path) == 1)
    open_session(path)
  })
}

output$session_buttons <- renderUI({
  tagList(
    if (has_data()) downloadButton("save_session", "Save session"),
    if (can_open_sessions()) {
      shinyFiles::shinyFilesButton("session_file", "Open session",
        "Please select a session file (.rds)",
        multiple = FALSE
      )
    },
    span(
      style = "margin-left: 10px;",
      "Keep the data, folds, models and ensemble in a file to continue",
      "later.",
      if (can_open_sessions()) {
        "Only open sessions from people you trust."
      }
    )
  )
})
# nolint end
