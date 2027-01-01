# Session files: the data and results of the interface in one .rds file, to
# continue an analysis later. terra rasters point to memory of the running
# R session, so they are packed before saving and unpacked when opening.

session_format <- 1L

# Apply `f` to every element of a list with class `what`, at any depth.
# Data frames and plots are left as they are.
map_class <- function(x, what, f) {
  if (inherits(x, what)) {
    return(f(x))
  }
  if (is.list(x) && !inherits(x, c("data.frame", "ggplot", "gg"))) {
    # On the plain list, whatever the methods of its class.
    out <- lapply(unclass(x), map_class, what = what, f = f)
    attributes(out) <- attributes(x)
    return(out)
  }
  x
}

# `content` is a list of the state of the interface (controllers/
# ui_session.R).
write_session <- function(content, file) {
  out <- list(
    format = session_format,
    version = as.character(utils::packageVersion("sdmApp")),
    content = map_class(content, "SpatRaster", terra::wrap)
  )
  class(out) <- "sdmApp_session"
  saveRDS(out, file)
  invisible(file)
}

read_session <- function(file) {
  x <- tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (!inherits(x, "sdmApp_session")) {
    stop("This is not an sdmApp session file.", call. = FALSE)
  }
  if (!identical(x$format, session_format)) {
    stop("This session was saved with sdmApp ", x$version, ", in a format ",
      "that this version cannot read. Update sdmApp to open it.",
      call. = FALSE
    )
  }
  map_class(x$content, "PackedSpatRaster", terra::unwrap)
}

# R session files can run code when they are used: opening them is allowed
# on the user's own computer, not on a server shared with others, unless
# its administrator sets options(sdmApp.open_sessions = TRUE).
can_open_sessions <- function() {
  isTRUE(getOption(
    "sdmApp.open_sessions", shiny::getShinyOption(".sessions", FALSE)
  ))
}
