# Package index

## Launch the application

- [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md) :
  Start the sdmApp graphical user interface

## Data

Read layers and occurrences, or download them from WorldClim and GBIF.

- [`sdmApp_read_layers()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_read_layers.md)
  : Read environmental layers
- [`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md)
  : Occurrence table as presence/absence points
- [`sdmApp_gbif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_gbif.md)
  : Download occurrences from GBIF
- [`sdmApp_background()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_background.md)
  : Add background points to presences
- [`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md)
  : Download current WorldClim bioclimatic variables
- [`sdmApp_cmip6()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cmip6.md)
  : Download future CMIP6 bioclimatic variables

## Models

Fit and cross-validate models, combine them, project them to new
conditions and interpret them.

- [`sdmApp_methods()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_methods.md)
  : Modelling methods available in sdmApp
- [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
  : Fit and cross-validate a species distribution model
- [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
  : Tune the settings of a model by cross-validation
- [`sdmApp_tuning_grid()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tuning_grid.md)
  : Default grid of settings to tune
- [`sdmApp_null()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_null.md)
  : Null-model significance of a model
- [`sdmApp_ssb()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ssb.md)
  : Spatial sorting bias of cross-validation folds
- [`sdmApp_compare()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_compare.md)
  : Compare fitted models
- [`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md)
  : Ensemble of fitted models
- [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)
  : Project a model to new conditions
- [`sdmApp_importance()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_importance.md)
  : Permutation importance of the predictors
- [`sdmApp_response()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_response.md)
  : Response curves
- [`sdmApp_odmap()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_odmap.md)
  : ODMAP protocol of an analysis

## Mapping helpers

Plot rasters and presence/absence surfaces.

- [`sdmApp_RasterPlot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_RasterPlot.md)
  : Plot a continuous raster
- [`sdmApp_PA()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_PA.md)
  : Plot a presence/absence map
- [`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
  : Mask a probability-of-occurrence map with a presence/absence map

## Ecological-niche factor analysis

Select predictors from the species’ marginality and specialization.

- [`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md)
  : Ecological-niche factor analysis (ENFA)
- [`sdmApp_enfa_plot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa_plot.md)
  : Plot an ecological-niche factor analysis
- [`sdmApp_broken_stick()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_broken_stick.md)
  : Broken-stick rule

## Occurrence data

Reduce sampling bias in occurrence records.

- [`sdmApp_thin()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_thin.md)
  : Spatial thinning of occurrence records

## Model evaluation and predictor screening

Evaluate models with presence/absence (TSS) or presence-only (Boyce)
data, screen collinear predictors, and flag novel conditions when
projecting.

- [`sdmApp_tss()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tss.md)
  : True skill statistic
- [`sdmApp_boyce()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_boyce.md)
  : Continuous Boyce index
- [`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md)
  : Variance inflation factors of environmental predictors
- [`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md)
  : Multivariate environmental similarity surface (MESS)

## Cross-validation

- [`sdmApp_cluster_folds()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cluster_folds.md)
  : Environmental cross-validation folds
- [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
  : Explore spatial cross-validation folds
