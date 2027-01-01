# Tune the settings of a model by cross-validation

Fits a method with every combination of settings of a grid, with the
same folds and background sample as
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md),
and compares them with their mean cross-validated AUC, TSS and Boyce
index. Choosing settings this way, rather than relying on defaults,
avoids over- or under-fitted models (Radosavljevic and Anderson 2014;
Muscarella et al. 2014); with spatial folds it favours models that
transfer to new areas.

## Usage

``` r
sdmApp_tune(
  env,
  occ,
  species,
  method,
  grid = NULL,
  k = 5,
  fold_ids = NULL,
  seed = 1994,
  background_size = 5000,
  metric = c("auc", "tss", "boyce"),
  cores = 1
)
```

## Arguments

- env:

  A `SpatRaster` of the predictors (all its layers are used). Their
  names must be valid in R (see
  [`make.names()`](https://rdrr.io/r/base/make.names.html)).

- occ:

  An `sf` object of presence (1) and absence or background (0) points,
  for example from
  [`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md).

- species:

  Name of the 0/1 column of `occ`.

- method:

  Modelling method, see Details.

- grid:

  A data frame of settings, one combination per row (see the Settings
  section of
  [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md));
  by default
  [`sdmApp_tuning_grid()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tuning_grid.md).

- k:

  Number of random folds (ignored when `fold_ids` is given).

- fold_ids:

  Optional fold number of each row of `occ`. Points without fold (`NA`)
  are left out of the cross-validation; the final model still uses them.

- seed:

  Seed for the random folds, the background sample and the methods
  drawing random numbers (random forests, boosted regression trees,
  support vector machines), so that results are reproducible.

- background_size:

  Number of random cells used by the Boyce index.

- metric:

  The metric choosing the `best` settings: `"auc"`, `"tss"` or `"boyce"`
  (highest mean).

- cores:

  Number of CPU cores: the settings are compared in parallel when
  greater than 1. Every model is seeded, so the results do not depend on
  the number of cores.

## Value

An object of class `sdmApp_tuning`: a list with the `method`, the
`metric`, the `results` (the grid with the mean and standard deviation
of each metric, best first) and the `best` settings, a list to pass to
the `params` argument of
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md).

## References

Muscarella, R., Galante, P. J., Soley-Guardia, M., Boria, R. A., Kass,
J. M., Uriarte, M. and Anderson, R. P. (2014). ENMeval: an R package for
conducting spatially independent evaluations and estimating optimal
model complexity for Maxent ecological niche models. *Methods in Ecology
and Evolution*, 5, 1198–1205.
[doi:10.1111/2041-210X.12261](https://doi.org/10.1111/2041-210X.12261)

Radosavljevic, A. and Anderson, R. P. (2014). Making better Maxent
models of species distributions: complexity, overfitting and evaluation.
*Journal of Biogeography*, 41, 629–643.
[doi:10.1111/jbi.12227](https://doi.org/10.1111/jbi.12227)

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
  tuning <- sdmApp_tune(env, occ, "Faidherbia.albida",
    method = "glm", k = 3
  )
  tuning
  fit <- sdmApp_fit(env, occ, "Faidherbia.albida",
    method = "glm", k = 3, params = tuning$best
  )
}
# }
```
