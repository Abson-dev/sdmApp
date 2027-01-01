# Project a model to new conditions

Predicts a fit
([`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md))
or an ensemble
([`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md))
on new layers holding the predictors under the same names, for example a
future climate scenario.

## Usage

``` r
sdmApp_project(x, newenv, uncertainty = TRUE)
```

## Arguments

- x:

  An `sdmApp_fit` or `sdmApp_ensemble` object.

- newenv:

  A `SpatRaster` of the projection layers. Cells of a category that the
  fitted layers do not have are not predicted, and count as novel
  conditions.

- uncertainty:

  Map the uncertainty of the projection: the standard deviation across
  the fold models of a fit, or across the members of an ensemble (with
  their `agreement`, see
  [`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md)).
  For projections to future climates the spread between models is often
  the largest source of uncertainty.

## Value

An object of class `sdmApp_projection`: a list with the projected
suitability (`prediction`) and `presence_absence` (with the model's
threshold), the `mess` map
([`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md);
for an ensemble, the minimum over its members), the percentage of the
area with novel conditions (`novel_percent`) and, when asked for,
`uncertainty` (and `agreement` for an ensemble). When `newenv` shares
the grid of the fitted maps, also the `change` in suitability, the
`range_change` map (absent, lost, gained, stable presence) and a
`range_summary` table, in numbers of cells and, when the coordinate
reference system is known, in km2. Prefer the areas for layers in
longitude and latitude, whose cells get smaller towards the poles.
