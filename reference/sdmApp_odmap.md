# ODMAP protocol of an analysis

Starts the ODMAP protocol (Overview, Data, Model, Assessment,
Prediction: Zurell et al. 2020), the standard for reporting species
distribution models in publications. The elements that can be read from
the models are filled in; the others are listed as left to complete, as
they need the knowledge of the authors (hypotheses, sampling design,
sources of the data, ...).

## Usage

``` r
sdmApp_odmap(x, projection = NULL, info = NULL)
```

## Arguments

- x:

  A model
  ([`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)),
  a list of models, or an ensemble
  ([`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md)).

- projection:

  Optional projection of `x`
  ([`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)).

- info:

  Optional named character vector (or list) of elements to fill in or
  replace, named after their `id`, for example
  `c(o_authorship_1 = "Title of the study")`.

## Value

A data frame of class `sdmApp_odmap` with one row per element of the
protocol: its `section`, `subsection`, `element`, `Value` (empty when
left to complete) and `id`.

## Details

Only facts recorded in the objects are written. Read every element
before publishing: in particular, the function cannot know whether zeros
are true absences or background points, nor how the predictors were
made.

The first four columns, written to a CSV file, are in the format that
the ODMAP web application of the authors of the protocol imports, to
complete the protocol there.

## References

Zurell, D., Franklin, J., Koenig, C., et al. (2020). A standard protocol
for reporting species distribution models. *Ecography*, 43, 1261–1277.
[doi:10.1111/ecog.04960](https://doi.org/10.1111/ecog.04960)

## Examples

``` r
# \donttest{
if (requireNamespace("dismo", quietly = TRUE)) {
  env <- sdmApp_read_layers(system.file("extdata",
    c("bio1.tif", "bio12.tif"),
    package = "sdmApp"
  ))
  occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
    package = "sdmApp"
  ))
  occ <- sdmApp_occurrences(occ[1:500, ], "X_WGS84", "Y_WGS84",
    "Faidherbia.albida",
    crs = terra::crs(env)
  )
  fit <- sdmApp_fit(env, occ, "Faidherbia.albida", method = "glm", k = 3)
  odmap <- sdmApp_odmap(fit, info = c(
    o_authorship_1 = "Faidherbia albida in Niakhar",
    o_location_1 = "Niakhar, Senegal"
  ))
  odmap
  # To complete it in a spreadsheet or in the ODMAP web application:
  utils::write.csv(odmap[, 1:4], file.path(tempdir(), "odmap.csv"),
    row.names = FALSE
  )
}
# }
```
