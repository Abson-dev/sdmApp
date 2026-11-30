# Project a model to new conditions

Predicts a fit
([`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md))
or an ensemble
([`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md))
on new layers holding the predictors under the same names, for example a
future climate scenario.

## Usage

``` r
sdmApp_project(x, newenv)
```

## Arguments

- x:

  An `sdmApp_fit` or `sdmApp_ensemble` object.

- newenv:

  A `SpatRaster` of the projection layers.

## Value

An object of class `sdmApp_projection`: a list with the projected
suitability (`prediction`) and `presence_absence` (with the model's
threshold), and the `mess` map
([`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md);
for an ensemble, the minimum over its members). When `newenv` shares the
grid of the fitted maps, also the `change` in suitability, the
`range_change` map (absent, lost, gained, stable presence) and a
`range_summary` table.
