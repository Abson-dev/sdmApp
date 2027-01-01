# Reading and downloading data.

#' Read environmental layers
#'
#' Reads raster files into a single `SpatRaster`, one layer per file named
#' after the file (made a valid R name: `"land use.tif"` gives
#' `land.use`). Only the first band of a file is read. Layers that do not
#' share the geometry of the first one are projected or resampled
#' onto it (nearest neighbour for categorical layers, bilinear otherwise).
#'
#' @param paths Paths of raster files (any format read by \pkg{terra}).
#' @param categorical Names (file names without extension) of the
#'   categorical layers, converted to factors. Give them for projection
#'   layers too, so that their codes are not averaged when resampled.
#'
#' @return A `SpatRaster`.
#' @examples
#' env <- sdmApp_read_layers(system.file("extdata",
#'   c("bio1.tif", "bio12.tif"),
#'   package = "sdmApp"
#' ))
#' names(env)
#' @export
sdmApp_read_layers <- function(paths, categorical = character()) {
  if (length(paths) == 0L) {
    stop("No raster file selected.", call. = FALSE)
  }
  file_names <- tools::file_path_sans_ext(basename(paths))
  layer_names <- make.names(file_names, unique = TRUE)
  categorical <- layer_names[
    file_names %in% categorical | layer_names %in% categorical
  ]
  layers <- lapply(seq_along(paths), function(i) {
    r <- terra::rast(paths[[i]])
    if (terra::nlyr(r) > 1L) {
      warning("'", basename(paths[[i]]), "' has ", terra::nlyr(r), " bands: ",
        "only the first one is read.",
        call. = FALSE
      )
    }
    r <- r[[1]]
    names(r) <- layer_names[[i]]
    r
  })
  ref <- layers[[1]]
  layers <- lapply(layers, function(r) {
    is_cat <- names(r) %in% categorical
    if (!terra::compareGeom(ref, r, stopOnError = FALSE)) {
      method <- if (is_cat) "near" else "bilinear"
      if (!terra::same.crs(ref, r)) {
        r <- terra::project(r, ref, method = method)
      } else {
        r <- terra::resample(r, ref, method = method)
      }
    }
    if (is_cat) {
      r <- terra::as.factor(r)
    }
    r
  })
  terra::rast(layers)
}

#' Occurrence table as presence/absence points
#'
#' Turns a table of occurrences into an `sf` point layer holding a single
#' numeric presence (1) / absence (0) column named after `species`. Rows
#' with missing coordinates or species values are dropped.
#'
#' @param df A data frame.
#' @param lon,lat Names of the coordinate columns.
#' @param species Name of the 0/1 species column.
#' @param crs Coordinate reference system of the coordinates, for example
#'   `terra::crs(env)`.
#'
#' @return An `sf` object.
#' @examples
#' occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'   package = "sdmApp"
#' ))
#' sdmApp_occurrences(occ, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
#'   crs = "EPSG:4326"
#' )
#' @export
sdmApp_occurrences <- function(df, lon, lat, species, crs) {
  for (col in c(lon, lat, species)) {
    if (!col %in% names(df)) {
      stop("Column '", col, "' not found in the occurrence data.",
        call. = FALSE
      )
    }
  }
  pa <- suppressWarnings(as.numeric(as.character(df[[species]])))
  if (!all(pa[!is.na(pa)] %in% c(0, 1))) {
    stop("The species column '", species, "' must only contain 0 ",
      "(absence) and 1 (presence).",
      call. = FALSE
    )
  }
  out <- data.frame(
    lon = suppressWarnings(as.numeric(as.character(df[[lon]]))),
    lat = suppressWarnings(as.numeric(as.character(df[[lat]]))),
    pa = pa
  )
  out <- out[stats::complete.cases(out), , drop = FALSE]
  names(out)[3] <- species
  sf::st_as_sf(out, coords = c("lon", "lat"), crs = crs)
}

# Bounding box c(xmin, xmax, ymin, ymax) of a raster, in longitude/latitude.
lonlat_extent <- function(env) {
  poly <- terra::as.polygons(terra::ext(env), crs = terra::crs(env))
  as.vector(terra::ext(terra::project(poly, "EPSG:4326")))
}

#' Download occurrences from GBIF
#'
#' Georeferenced occurrences of a species from GBIF, within a
#' longitude/latitude bounding box, without records flagged with
#' geospatial issues or at (0, 0). Needs \pkg{rgbif} and an internet
#' connection.
#'
#' @param species Scientific name.
#' @param extent Bounding box `c(xmin, xmax, ymin, ymax)` in degrees.
#' @param limit Maximum number of records.
#'
#' @return A data frame of unique `lon`, `lat` coordinates.
#' @export
sdmApp_gbif <- function(species, extent, limit = 2000) {
  if (!requireNamespace("rgbif", quietly = TRUE)) {
    stop("Install the 'rgbif' package to download GBIF occurrences.",
      call. = FALSE
    )
  }
  res <- rgbif::occ_data(
    scientificName = species,
    hasCoordinate = TRUE,
    hasGeospatialIssue = FALSE,
    decimalLongitude = sprintf("%f,%f", extent[[1]], extent[[2]]),
    decimalLatitude = sprintf("%f,%f", extent[[3]], extent[[4]]),
    limit = limit
  )
  d <- res$data
  if (is.null(d) || nrow(d) == 0L) {
    stop("GBIF returned no georeferenced occurrence for '", species,
      "' in this area.",
      call. = FALSE
    )
  }
  xy <- data.frame(
    lon = as.numeric(d$decimalLongitude),
    lat = as.numeric(d$decimalLatitude)
  )
  xy <- xy[stats::complete.cases(xy) & !(xy$lon == 0 & xy$lat == 0), ]
  unique(xy)
}

#' Add background points to presences
#'
#' Presence points plus background (pseudo-absence) points drawn from the
#' cells of `env` holding no presence.
#'
#' By default the background is drawn at random over the whole area. Two
#' common refinements are available. `buffer` draws it only within a
#' distance of the presences, so that it reflects the area the species
#' could reach rather than conditions far away (VanDerWal et al. 2009).
#' `bias` draws it in proportion to a sampling-effort surface, for example
#' the density of records of related species (a target-group background),
#' so that presences and background share the same sampling bias, which
#' then cancels out (Phillips et al. 2009).
#'
#' @param presence A two-column matrix or data frame of presence
#'   coordinates, in the coordinate reference system of `env`.
#' @param env A `SpatRaster`; background points are drawn from its cells
#'   with values.
#' @param n Number of background points.
#' @param species Name of the species, used (made syntactic) for the 0/1
#'   column.
#' @param seed Seed of the random sample.
#' @param buffer Optional distance in kilometres: background points are
#'   drawn only within this distance of a presence.
#' @param bias Optional `SpatRaster` of non-negative sampling weights
#'   (resampled to `env` if needed); cells are drawn with probability
#'   proportional to their weight, and cells with a missing or zero weight
#'   are never drawn.
#'
#' @return A data frame with `x`, `y` and the 0/1 species column. A warning
#'   is given when fewer than `n` cells are available.
#'
#' @references
#' Phillips, S. J., Dudik, M., Elith, J., Graham, C. H., Lehmann, A.,
#' Leathwick, J. and Ferrier, S. (2009). Sample selection bias and
#' presence-only distribution models: implications for background and
#' pseudo-absence data. *Ecological Applications*, 19, 181--197.
#' \doi{10.1890/07-2153.1}
#'
#' VanDerWal, J., Shoo, L. P., Graham, C. and Williams, S. E. (2009).
#' Selecting pseudo-absence data for presence-only distribution modeling:
#' how far should you stray from what you know? *Ecological Modelling*,
#' 220, 589--594. \doi{10.1016/j.ecolmodel.2008.11.010}
#'
#' @examples
#' env <- sdmApp_read_layers(system.file("extdata", "bio1.tif",
#'   package = "sdmApp"
#' ))
#' occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
#'   package = "sdmApp"
#' ))
#' presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
#' # Background within 2 km of the presences.
#' table_2km <- sdmApp_background(presence[1:50, ], env,
#'   n = 200, species = "Faidherbia albida", buffer = 2
#' )
#' table(table_2km$Faidherbia.albida)
#' @export
sdmApp_background <- function(presence, env, n = 1000,
                              species = "species", seed = 1,
                              buffer = NULL, bias = NULL) {
  old_seed <- random_state()
  on.exit(restore_random_state(old_seed), add = TRUE)
  presence <- as.matrix(presence[, 1:2])
  cells <- terra::cellFromXY(env, presence)
  inside <- !is.na(cells)
  if (!any(inside)) {
    stop("No presence point falls inside the environmental layers.",
      call. = FALSE
    )
  }
  presence_cells <- unique(cells[inside])
  if (is.null(buffer) && is.null(bias)) {
    candidates <- sample_cells(env[[1]], 2 * n + length(presence_cells),
      seed,
      cells = TRUE, xy = TRUE
    )
    candidates <- candidates[!candidates$cell %in% presence_cells, ]
    candidates <- utils::head(candidates, n)
  }
  # Also when the sample above fell mostly on empty cells: this one draws
  # among the cells with values.
  if (!is.null(buffer) || !is.null(bias) || nrow(candidates) < n) {
    candidates <- weighted_background(
      env, presence[inside, , drop = FALSE], presence_cells, n, seed,
      buffer, bias
    )
  }
  if (nrow(candidates) < n) {
    warning("Only ", nrow(candidates), " background points could be drawn ",
      "(", n, " requested).",
      call. = FALSE
    )
  }
  out <- data.frame(
    x = c(presence[inside, 1], candidates$x),
    y = c(presence[inside, 2], candidates$y),
    pa = c(rep(1, sum(inside)), rep(0, nrow(candidates)))
  )
  names(out)[3] <- make.names(species)
  out
}

# Background cells drawn without replacement among the cells with values
# that hold no presence, within `buffer` km of a presence and in proportion
# to `bias`, when given.
weighted_background <- function(env, presence, presence_cells, n, seed,
                                buffer, bias) {
  layer <- env[[1]]
  cells <- terra::cells(layer)
  cells <- setdiff(cells, presence_cells)
  if (!is.null(buffer)) {
    if (!is.numeric(buffer) || length(buffer) != 1L || !(buffer > 0)) {
      stop("'buffer' must be a single positive distance in kilometres.",
        call. = FALSE
      )
    }
    points <- terra::vect(presence, crs = terra::crs(env))
    zone <- terra::aggregate(terra::buffer(points, width = buffer * 1000))
    near <- terra::cells(layer, zone)[, "cell"]
    cells <- intersect(cells, near)
  }
  prob <- NULL
  if (!is.null(bias)) {
    if (!inherits(bias, "SpatRaster")) {
      stop("'bias' must be a SpatRaster of sampling weights.", call. = FALSE)
    }
    if (!terra::compareGeom(bias, layer, stopOnError = FALSE)) {
      bias <- terra::resample(bias, layer)
    }
    w <- terra::values(bias[[1]])[cells, 1]
    if (any(w < 0, na.rm = TRUE)) {
      stop("'bias' must not have negative values.", call. = FALSE)
    }
    keep <- !is.na(w) & w > 0
    cells <- cells[keep]
    prob <- w[keep]
  }
  if (length(cells) == 0L) {
    return(data.frame(cell = integer(), x = numeric(), y = numeric()))
  }
  set.seed(seed)
  drawn <- if (length(cells) == 1L) {
    cells
  } else {
    sample(cells, min(n, length(cells)), prob = prob)
  }
  xy <- terra::xyFromCell(layer, drawn)
  data.frame(cell = drawn, x = xy[, 1], y = xy[, 2])
}

# Check the folder given by the user for downloads, creating it if needed.
# There is no default folder: nothing is written where the user did not ask.
download_folder <- function(path) {
  path_ok <- is.character(path) && length(path) == 1L && !is.na(path) &&
    nzchar(path)
  if (!path_ok) {
    stop("'path' must be the path of a single folder.", call. = FALSE)
  }
  if (!dir.exists(path) &&
        !dir.create(path, recursive = TRUE, showWarnings = FALSE)) {
    stop("The folder '", path, "' could not be created.", call. = FALSE)
  }
  path
}

# geodata returns NULL, not an error, when a download fails.
check_download <- function(r) {
  if (is.null(r)) {
    stop("The WorldClim download failed. Check the internet connection, ",
      "or try again later.",
      call. = FALSE
    )
  }
  r
}

# Rename WorldClim / CMIP6 bioclimatic layers to bio1 ... bio19, so that
# current and future layers have the same names.
harmonise_bio_names <- function(r) {
  num <- suppressWarnings(
    as.integer(sub(".*bio_?0*([0-9]+)$", "\\1", names(r)))
  )
  if (all(!is.na(num))) {
    names(r) <- paste0("bio", num)
  }
  r
}

#' Download current WorldClim bioclimatic variables
#'
#' The 19 bioclimatic variables of WorldClim 2.1 (Fick and Hijmans 2017),
#' cropped to a longitude/latitude bounding box and named `bio1` ...
#' `bio19`. Needs \pkg{geodata} and an internet connection. The global
#' files are downloaded to `path` and used again by later calls with the
#' same `path`.
#'
#' @param extent Bounding box `c(xmin, xmax, ymin, ymax)` in degrees.
#' @param res Resolution in minutes of a degree: 10, 5, 2.5 or 0.5.
#' @param path Folder where the downloads are written, created if needed.
#'   There is no default. Use `tempdir()` to keep them for the current
#'   session only, or a folder of yours to keep them between sessions.
#'
#' @return A `SpatRaster`.
#' @references Fick, S. E. and Hijmans, R. J. (2017). WorldClim 2: new 1-km
#'   spatial resolution climate surfaces for global land areas.
#'   *International Journal of Climatology*, 37, 4302--4315.
#'   \doi{10.1002/joc.5086}
#' @examples
#' if (interactive()) {
#'   env <- sdmApp_worldclim(c(-17.6, -11.3, 12.2, 16.8), path = tempdir())
#' }
#' @export
sdmApp_worldclim <- function(extent, res = 10, path) {
  path <- download_folder(path)
  if (!requireNamespace("geodata", quietly = TRUE)) {
    stop("Install the 'geodata' package to download WorldClim data.",
      call. = FALSE
    )
  }
  r <- check_download(
    geodata::worldclim_global(var = "bio", res = res, path = path)
  )
  harmonise_bio_names(terra::crop(r, terra::ext(extent)))
}

#' Download future CMIP6 bioclimatic variables
#'
#' Bioclimatic variables projected by a CMIP6 climate model (WorldClim 2.1
#' downscaling), cropped to a longitude/latitude bounding box and named
#' `bio1` ... `bio19`, like [sdmApp_worldclim()]. Needs \pkg{geodata} and
#' an internet connection. The global files are downloaded to `path` and
#' used again by later calls with the same `path`.
#'
#' @inheritParams sdmApp_worldclim
#' @param model Climate model, for example `"MPI-ESM1-2-HR"`.
#' @param ssp Shared socio-economic pathway: `"126"`, `"245"`, `"370"` or
#'   `"585"`.
#' @param time Period: `"2021-2040"`, `"2041-2060"`, `"2061-2080"` or
#'   `"2081-2100"`.
#' @param template Optional `SpatRaster` (the current layers): when it has
#'   the same coordinate reference system but another grid, the layers are
#'   resampled onto it, so that change maps can be computed.
#'
#' @return A `SpatRaster`.
#' @examples
#' if (interactive()) {
#'   future <- sdmApp_cmip6(c(-17.6, -11.3, 12.2, 16.8),
#'     model = "MPI-ESM1-2-HR", ssp = "245", time = "2041-2060",
#'     path = tempdir()
#'   )
#' }
#' @export
sdmApp_cmip6 <- function(extent, model, ssp, time, res = 10, path,
                         template = NULL) {
  path <- download_folder(path)
  if (!requireNamespace("geodata", quietly = TRUE)) {
    stop("Install the 'geodata' package to download WorldClim data.",
      call. = FALSE
    )
  }
  r <- check_download(geodata::cmip6_world(
    model = model, ssp = ssp, time = time, var = "bioc", res = res,
    path = path
  ))
  r <- harmonise_bio_names(terra::crop(r, terra::ext(extent)))
  resample <- !is.null(template) && terra::same.crs(r, template) &&
    !terra::compareGeom(r, template, stopOnError = FALSE)
  if (resample) {
    r <- terra::resample(r, template)
  }
  r
}
