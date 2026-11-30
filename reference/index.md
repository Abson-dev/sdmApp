# Package index

## Launch the application

- [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md) :
  Start the sdmApp graphical user interface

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

- [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
  : Explore spatial cross-validation folds
