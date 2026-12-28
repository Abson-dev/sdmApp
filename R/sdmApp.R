#' Start the sdmApp graphical user interface
#'
#' Launches the 'shiny' application that lets non-expert R users model
#' species distribution through a reproducible, point-and-click workflow.
#'
#' The interface works on \pkg{terra} rasters and \pkg{sf} points and
#' relies on a number of modelling engines (\pkg{dismo},
#' \pkg{randomForest}, \pkg{kernlab} and \pkg{blockCV}); the
#' ecological-niche factor analysis is computed by [sdmApp_enfa()].
#' Those packages are listed under `Suggests` to keep the installation
#' footprint small; [sdmApp()] checks that they are available and returns an
#' informative error listing anything missing. \pkg{rJava} (and Java) is
#' only needed for the MaxEnt model.
#'
#' Tuning and null models of slow methods (boosted regression trees,
#' MaxEnt, random forests, SVMs) run on several CPU cores: by default one
#' less than the machine has, at most 4. Set `options(sdmApp.cores = n)`
#' before launching the interface to change it (1 turns parallel computing
#' off). Results do not depend on the number of cores.
#'
#' Climate layers downloaded from the interface are written to the
#' temporary folder of the R session and deleted with it. To keep them
#' between sessions, set `options(sdmApp.download_dir = "a/folder")` before
#' launching the interface.
#'
#' The analysis can be saved to a session file and opened later. As R files
#' can run code, only open sessions from people you trust; opening sessions
#' is turned off when the application is deployed on a server
#' (`shiny.server = TRUE`), unless `options(sdmApp.open_sessions = TRUE)` is
#' set there.
#'
#' @param maxRequestSize Numeric. Maximum allowed size, in megabytes, for
#'   uploaded files. Must be a single positive number. Defaults to 50.
#' @param debug Logical. If `TRUE`, enable 'shiny' debugging options
#'   (full stack trace and trace).
#' @param theme Character. Style sheet for the interface. One of
#'   `"IHSN"` (default), `"yeti"`, `"journal"` or `"flatly"`.
#' @param ... Further options (for example `host`, `port` or
#'   `launch.browser`) passed to the `options` argument of
#'   [shiny::shinyApp()]. By default the app opens in a web browser.
#' @param shiny.server Logical. If `TRUE`, return the application as a
#'   [shiny::shinyApp()] object instead of launching it. Useful for
#'   deploying `sdmApp` behind shiny-server.
#'
#' @return If `shiny.server = TRUE`, a [shiny::shinyApp()] object.
#'   Otherwise the function is called for its side effect of starting the
#'   interactive interface and returns the value of [shiny::runApp()]
#'   invisibly. The global [options()] that the application needs
#'   (`shiny.maxRequestSize`, `shiny.fullstacktrace`, `shiny.trace`) are
#'   set when it starts and restored when it stops, in both cases.
#'
#' @author Aboubacar HEMA
#'
#' @importFrom shiny runApp shinyApp shinyOptions
#' @export
#'
#' @examples
#' if (interactive()) {
#'   library(sdmApp)
#'   sdmApp()
#' }
sdmApp <- function(maxRequestSize = 50, debug = FALSE, theme = "IHSN",
                   ..., shiny.server = FALSE) {

  size_ok <- is.numeric(maxRequestSize) && length(maxRequestSize) == 1L &&
    !is.na(maxRequestSize) && maxRequestSize > 0
  if (!size_ok) {
    stop("argument 'maxRequestSize' must be a single positive numeric ",
         "value (in megabytes).", call. = FALSE)
  }
  if (!is.logical(debug) || length(debug) != 1L || is.na(debug)) {
    stop("argument 'debug' must be TRUE or FALSE.", call. = FALSE)
  }
  valid_themes <- c("yeti", "journal", "flatly", "IHSN")
  theme_ok <- is.character(theme) && length(theme) == 1L &&
    theme %in% valid_themes
  if (!theme_ok) {
    stop("Invalid value for argument 'theme'. Use one of: ",
         paste(valid_themes, collapse = ", "), ".", call. = FALSE)
  }

  .sdmApp_check_deps()

  appDir <- system.file("shiny", "sdmApp", package = "sdmApp")
  if (identical(appDir, "")) {
    stop("Could not find the sdmApp Shiny directory. ",
         "Try re-installing the 'sdmApp' package.", call. = FALSE)
  }

  # Set when the app starts, not here, and put back when it stops: the
  # user's options are also left alone when the app is only returned. The
  # random number generator, which the app seeds, is restored too.
  set_app_options <- function() {
    old_opts <- options(
      shiny.maxRequestSize = ceiling(maxRequestSize) * 1024^2,
      shiny.fullstacktrace = debug,
      shiny.trace = debug
    )
    old_seed <- random_state()
    shiny::onStop(function() {
      options(old_opts)
      restore_random_state(old_seed)
    })
  }

  shiny::shinyOptions(.startdir = getwd())
  shiny::shinyOptions(.appDir = appDir)

  guitheme <- switch(
    theme,
    yeti    = "bootswatch_yeti.css",
    journal = "bootswatch_journal.css",
    flatly  = "bootswatch_flatly.css",
    IHSN    = "ihsn-root.css"
  )
  shiny::shinyOptions(.guitheme = guitheme)
  shiny::shinyOptions(.guijsfile = NULL)
  # Session files can only be opened by users running the app themselves.
  shiny::shinyOptions(.sessions = !shiny.server)

  source_from_appdir <- function(filename) {
    source(file.path(appDir, filename), local = parent.frame(),
           chdir = TRUE)$value
  }

  # global.R checks this flag to know it is being sourced by sdmApp() and
  # must not overwrite the theme chosen above with its deployment defaults.
  shiny::shinyOptions(sdmAppInvoked = TRUE)
  source_from_appdir("global.R")
  shiny::shinyOptions(sdmAppInvoked = NULL)

  app_options <- utils::modifyList(list(launch.browser = TRUE), list(...))
  app <- shiny::shinyApp(
    ui     = source_from_appdir("ui.R"),
    server = source_from_appdir("server.R"),
    onStart = set_app_options,
    options = app_options
  )

  if (shiny.server) {
    return(app)
  }
  invisible(shiny::runApp(app))
}

# Internal: verify that the suggested packages needed by the interface are
# installed, and stop with an actionable message otherwise.
.sdmApp_check_deps <- function() {
  # rJava is deliberately not listed: it is only needed by MaxEnt, which
  # reports a clear error in the interface when Java is unavailable.
  needed <- c(
    "shinyFiles", "DT", "ggcorrplot", "haven", "readxl", "highr", "terra",
    "blockCV", "automap", "dismo", "randomForest", "kernlab"
  )
  installed <- vapply(needed, requireNamespace, logical(1), quietly = TRUE)
  missing <- needed[!installed]
  if (length(missing) > 0L) {
    stop(
      "The sdmApp interface needs the following package",
      if (length(missing) > 1L) "s" else "",
      " which ",
      if (length(missing) > 1L) "are" else "is",
      " not installed:\n  ",
      paste(missing, collapse = ", "),
      "\n\nInstall with:\n  install.packages(c(",
      paste(sprintf('"%s"', missing), collapse = ", "),
      "))",
      call. = FALSE
    )
  }
  invisible(TRUE)
}
