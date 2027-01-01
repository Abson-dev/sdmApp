# Fit and cross-validate a species distribution model

The occurrence points are split into folds, randomly or with `fold_ids`
(for example the `folds_ids` of a
[`blockCV::cv_spatial()`](https://rdrr.io/pkg/blockCV/man/cv_spatial.html)
object). For each fold a model is fitted on the other folds and
evaluated on the left-out points with the AUC, the maximum true skill
statistic
([`sdmApp_tss()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tss.md))
and the continuous Boyce index
([`sdmApp_boyce()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_boyce.md),
against `background_size` random cells). The out-of-fold predictions of
all folds are pooled to choose the presence/absence threshold (maximum
TSS). The model used for the maps is then fitted on all the data. The
spread of the fold models' predictions (their standard deviation, cell
by cell) maps where the prediction depends on which points were used,
that is its uncertainty.

## Usage

``` r
sdmApp_fit(
  env,
  occ,
  species,
  method = "glm",
  k = 5,
  fold_ids = NULL,
  seed = 1994,
  background_size = 5000,
  uncertainty = TRUE,
  params = list()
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

- uncertainty:

  Map the standard deviation of the fold models' predictions (one more
  prediction per fold).

- params:

  Settings of the method, as a named list replacing its defaults (see
  the Settings section), for example the `best` settings found by
  [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md).

## Value

An object of class `sdmApp_fit`: a list with the `method`, the
`predictors`, the fitting `data`, the per-fold `models` and
`fold_metrics` (AUC, TSS and Boyce index of each fold), the pooled
out-of-fold predictions `oof` and their `evaluation`, the `threshold`,
the final `model`, the `settings` used, and the maps: `prediction`
(suitability), `presence_absence`, `presence_probability` and, when
asked for, `uncertainty` (standard deviation across fold models).

## Details

Methods (see
[`sdmApp_methods()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_methods.md)):
`"bioclim"`, `"domain"` and `"mahal"` (profile methods of dismo, using
the presences only), `"glm"` (logistic regression), `"maxent"` (MaxEnt,
needs Java and rJava), `"maxnet"` (MaxEnt without Java, Phillips et al.
2017, with feature classes chosen from the number of presences as in
MaxEnt's auto features), `"brt"` (boosted regression trees with gbm, set
up as recommended by Elith et al. 2008, the number of trees chosen by
internal cross-validation), `"rf"` (random forest) and `"svm"` (support
vector machine with kernlab).

Categorical predictors are layers with categories
([`terra::as.factor()`](https://rspatial.github.io/terra/reference/is.bool.html)).
The profile methods do not accept them. A `"glm"` cannot predict for a
category absent from its fitting data: these cells are missing from the
maps, and such test points from the evaluation of their fold.

## Settings

Profile methods have no settings. The others, with their defaults:

- `glm`: `quadratic = FALSE` (add squared terms of the numeric
  predictors, for unimodal responses) and `balanced = FALSE` (see
  below).

- `maxent`: `betamultiplier = 1` (regularization multiplier).

- `maxnet`: `regmult = 1` (regularization multiplier: higher values give
  smoother models) and `classes = "auto"` (feature classes, for example
  `"lq"` or `"lqh"`; `"auto"` chooses them from the number of presences:
  linear below 10, plus quadratic from 10, plus hinge from 15).

- `brt`: `tree_complexity = 3` (interaction depth),
  `learning_rate = NULL` (0.005 below 250 points, 0.01 otherwise),
  `bag_fraction = 0.75` and `balanced = FALSE`.

- `rf`: `ntree = 500`, `mtry = NULL` (a third of the predictors) and
  `nodesize = 5`.

- `svm`: `C = 1` (cost of constraint violations).

With `balanced = TRUE`, presences and absences get the same total weight
(each absence weighs the number of presences divided by the number of
absences). This is recommended for presence-background data, where
thousands of background points would otherwise swamp the presences
(Barbet-Massin et al. 2012).

## References

Barbet-Massin, M., Jiguet, F., Albert, C. H. and Thuiller, W. (2012).
Selecting pseudo-absences for species distribution models: how, where
and how many? *Methods in Ecology and Evolution*, 3, 327–338.
[doi:10.1111/j.2041-210X.2011.00172.x](https://doi.org/10.1111/j.2041-210X.2011.00172.x)

Elith, J., Leathwick, J. R. and Hastie, T. (2008). A working guide to
boosted regression trees. *Journal of Animal Ecology*, 77, 802–813.
[doi:10.1111/j.1365-2656.2008.01390.x](https://doi.org/10.1111/j.1365-2656.2008.01390.x)

Phillips, S. J., Anderson, R. P., Dudik, M., Schapire, R. E. and Blair,
M. E. (2017). Opening the black box: an open-source release of Maxent.
*Ecography*, 40, 887–893.
[doi:10.1111/ecog.03049](https://doi.org/10.1111/ecog.03049)

## See also

[`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
to choose the settings,
[`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md),
[`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md),
[`sdmApp_importance()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_importance.md)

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
  fit
  sdmApp_importance(fit)
}
#>   variable importance percent
#> 1     bio1     1.0054    63.2
#> 2    bio12     0.5850    36.8
# }
```
