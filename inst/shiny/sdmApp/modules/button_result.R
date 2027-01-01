# Result of a computation run when a button is clicked.
#
# Pages are rendered again every time they are visited, which resets their
# buttons to "never clicked": a shiny::eventReactive() would then lose its
# result. Here the result is kept until the next click.
#
# Arguments:
#   input, id: the inputs, and the name of the button among them.
#   compute:   function computing the result. Its errors, including the
#              messages of shiny::validate(), are shown by the outputs
#              using the result.
#
# Returns a list of functions: `get()`, a reactive that waits silently until
# there is a result, and `set(value)`, which replaces the result (NULL: none
# yet), for example when a saved session is opened.
button_result <- function(input, id, compute) {
  state <- shiny::reactiveVal(NULL)
  shiny::observeEvent(input[[id]], {
    state(tryCatch(
      list(value = compute()),
      error = function(e) list(error = e)
    ))
  })
  list(
    get = shiny::reactive({
      s <- state()
      shiny::req(s)
      if (!is.null(s$error)) stop(s$error)
      s$value
    }),
    set = function(value) {
      state(if (!is.null(value)) list(value = value))
    }
  )
}
