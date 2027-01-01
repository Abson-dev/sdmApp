# Compare fitted models

A table comparing models fitted with
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md):
the mean and standard deviation of their cross-validated AUC, TSS and
Boyce index, their number of predictors, folds and settings. Models are
compared fairly only when they share the same occurrences and folds,
which the table shows.

## Usage

``` r
sdmApp_compare(fits, metric = c("auc", "tss", "boyce"))
```

## Arguments

- fits:

  A list of `sdmApp_fit` objects (`NULL` elements are dropped). Names,
  when given, label the models; otherwise their method is used.

- metric:

  The metric ordering the models (highest mean first): `"auc"`, `"tss"`
  or `"boyce"`.

## Value

A data frame with one row per model.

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
  glm <- sdmApp_fit(env, occ, "Faidherbia.albida",
    method = "glm", k = 3, uncertainty = FALSE
  )
  bioclim <- sdmApp_fit(env, occ, "Faidherbia.albida",
    method = "bioclim", k = 3, uncertainty = FALSE
  )
  sdmApp_compare(list(glm, bioclim))
}
#>                       model  method       auc     auc_sd        tss     tss_sd
#> 1 Generalized Linear Models     glm 0.4424491 0.02972284 0.05840209 0.03213462
#> 2                   Bioclim bioclim 0.3538889 0.04445247 0.01976304 0.01022468
#>        boyce  boyce_sd predictors points    folds settings
#> 1 -0.3470005 1.0490312          2    500 3 random defaults
#> 2 -0.1020493 0.1159408          2    500 3 random defaults
# }
```
