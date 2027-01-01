# Changelog

## sdmApp 0.2.0

### Categorical predictors, missing folds and input checks

- Fixed:
  [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md),
  [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
  and
  [`sdmApp_ssb()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ssb.md)
  failed or gave wrong results when a point with predictor values had no
  fold (`NA` in `fold_ids`). Such points are now left out of the
  cross-validation.
- Fixed: layers from files whose name is not valid in R (for example
  `land use.tif`) could not be used in models.
  [`sdmApp_read_layers()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_read_layers.md)
  now makes the names valid and unique. It also warns when a file has
  several bands, as it only reads the first one.
- Categorical predictors: a GLM no longer fails on a category absent
  from its fitting data (the prediction is missing there),
  [`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md)
  handles them (a category absent from the reference data is novel)
  instead of returning an empty map,
  [`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md)
  leaves them out, and
  [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)
  matches the categories of the projection layers with those of the
  fitted layers. In the interface, projection layers are read as
  categorical when the current ones are, so that their codes are no
  longer averaged.
- [`sdmApp_background()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_background.md)
  gives the number of points asked for when most of the raster is empty
  (islands, narrow coasts), as long as enough cells have values. The
  Boyce index also gets a larger sample there.
- [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
  and
  [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
  accept presences coded as logical or factor with every method,
  transform the points to the projection of the predictors when needed,
  and give clear messages for unusable inputs: invalid layer names, a
  species column that is missing or not 0/1, a constant predictor, a
  categorical predictor in a profile method, or an unusable `k`.

### Saved sessions

- The interface can save an analysis (data, folds, models and ensemble)
  to a file and open it later to continue: see the Data Upload tab. Only
  open sessions from people you trust, as R files can run code; opening
  them is turned off when the application is deployed on a server.
- Fixed: MaxEnt (maxnet) and random forest models saved with
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html) and read in a new R
  session could not predict.

### ODMAP protocol

- New
  [`sdmApp_odmap()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_odmap.md)
  starts the ODMAP protocol (Zurell et al. 2020), the standard for
  reporting species distribution models: it fills in what the models
  tell and lists what is left to complete. The R-Code tab downloads it
  as a CSV file that the ODMAP web application imports, with what the
  interface knows of the data (sources, thinning, folds, scenario).

### Models are kept when changing page

- Fixed: in the interface, coming back to a model page discarded its
  fitted model (and removed it from the R-Code tab, the comparison and
  the ensemble). Models, tuning results, significance tests, projections
  and the ensemble are now kept until they are run again, and a model
  page opens with the settings of its model.

### Fewer dependencies

- The mapping functions use terra: raster moves from Imports to
  Suggests. They still accept `Raster*` objects, and
  [`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
  still returns an object of the class it was given. It now also checks
  that two `SpatRaster` objects share the same grid.

### CRAN policies

- [`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md)
  and
  [`sdmApp_cmip6()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cmip6.md)
  no longer have a default `path`: give the folder where the downloads
  are written, for example
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html). They used to
  write to the user’s cache folder.
- Climate layers downloaded from the interface are written to the
  temporary folder of the session. Set
  `options(sdmApp.download_dir = "a/folder")` to keep them between
  sessions. The R-Code tab writes the folder in the script.
- `sdmApp(shiny.server = TRUE)` no longer changes the user’s
  [`options()`](https://rdrr.io/r/base/options.html): the application
  sets them when it starts and restores them when it stops.
- Functions with a `seed` argument restore the state of the random
  number generator when they finish, so they no longer affect the random
  numbers drawn afterwards. Their results are unchanged.

### Range change by area

- [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)
  gives the current, projected, lost, gained and stable range in km2 as
  well as in cells, and the range change as a percentage of area: cells
  in longitude and latitude get smaller towards the poles, so counting
  cells gave those far from the equator too much weight. The share of
  novel conditions (new `novel_percent` element) is also by area.

### Environmental folds with missing values

- Fixed: environmental cross-validation folds failed (“The input raster
  layer does not cover all the column points”) when an occurrence point
  fell on a cell without predictor values, for example on a coast. New
  [`sdmApp_cluster_folds()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cluster_folds.md)
  clusters the points that have values and gives the others no fold,
  which models ignore; the interface tells how many points were left
  out, and the R-Code tab uses the new function. With complete data the
  folds are unchanged.

### Example data in one click

- The Data Upload tab has a “Try with example data” button loading five
  predictors and a sample of 1,500 Niakhar occurrences of *Faidherbia
  albida*, so the whole workflow can be explored without one’s own
  files. The R-Code tab rebuilds them with
  [`system.file()`](https://rdrr.io/r/base/system.file.html), so the
  script runs on any machine.

### Spatial sorting bias

- New
  [`sdmApp_ssb()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ssb.md)
  measures the spatial sorting bias of each cross-validation fold
  (Hijmans 2012): the mean distance from test presences to the nearest
  training presence, divided by that of test absences. Well below 1, the
  AUC is inflated by distance alone. It agrees with
  [`dismo::ssb()`](https://rdrr.io/pkg/dismo/man/ssb.html).
- Fits keep the coordinates of their points (`cv$coords`) for this
  purpose, and the per-fold evaluation table of the interface shows the
  sorting bias.

### Comparing models

- New
  [`sdmApp_compare()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_compare.md)
  tabulates fitted models: the mean and standard deviation of their
  cross-validated AUC, TSS and Boyce index, their number of predictors
  and points, folds and settings, best first.
- The Ensemble page has a “Compare models” tab with this table, box
  plots of the metrics of every fold and the suitability maps side by
  side; the R-Code tab records the comparison.

### Partial dependence curves

- [`sdmApp_response()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_response.md)
  gains `type = "partial"`: partial dependence curves (Friedman 2001)
  average the predictions over a sample of the fitting points, instead
  of holding the other predictors at their median, which matters when
  predictors are correlated or interact. Marginal curves stay the
  default. The interface offers both.

### Documentation

- New vignette “A complete modelling workflow in R”
  ([`vignette("workflow")`](https://abson-dev.github.io/sdmApp/articles/workflow.md)):
  data, predictor screening, random, spatial and environmental
  cross-validation, tuning, significance tests, interpretation,
  ensembles, projections and uncertainty, with the exported functions.

### Parallel computing

- [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
  and
  [`sdmApp_null()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_null.md)
  gain a `cores` argument to fit the models on several CPU cores. Every
  model is seeded, so the results are identical whatever the number of
  cores. Starting the workers takes a few seconds: it pays off for slow
  methods (tuning boosted regression trees was twice as fast on 4 cores)
  but not for fast ones.
- The interface uses several cores for the tuning and null models of
  slow methods, set by `options(sdmApp.cores = ...)` (by default one
  less than the machine has, at most 4).

### HTML reports

- The R-Code tab can download an HTML report of the analysis: the script
  of every step is run again and shown with its results and maps, as a
  single self-contained file (images embedded, nothing fetched from the
  internet). It is made with knitr and the markdown package, so pandoc
  is not needed; markdown is added to Suggests.

### Significance of models

- New
  [`sdmApp_null()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_null.md)
  tests whether a model predicts better than chance: the
  presence/absence labels are shuffled and the model cross-validated
  again `n` times, with the same method, settings and folds, giving null
  distributions of the AUC, TSS and Boyce index, z scores and p-values
  (Raes and ter Steege 2007; Bohl et al. 2019).
- Fits keep their cross-validation folds and Boyce background (`cv`) for
  this purpose.
- The Model evaluation tab of every model page has a significance test
  with a plot of the null distributions; the R-Code tab records it.

### Environmental cross-validation

- The Spatial Analysis page “Cross-validation folds” (formerly “Spatial
  blocking”) can also build environmental folds with
  [`blockCV::cv_cluster()`](https://rdrr.io/pkg/blockCV/man/cv_cluster.html):
  points are grouped by k-means clustering of their predictor values, so
  each test fold holds conditions the model was not fitted on, as when
  projecting to a future climate (Roberts et al. 2017). Models, tuning
  and the R-Code tab use them like spatial blocks.
- Folds are seeded before calling blockCV, as `cv_cluster()` does not
  use its `seed` argument for point data.

### Background points for presence-only data

- [`sdmApp_background()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_background.md)
  can draw background points within a distance of the presences
  (`buffer`, VanDerWal et al. 2009) or in proportion to a
  sampling-effort surface (`bias`, for example a target-group density,
  Phillips et al. 2009). The default random draw is unchanged.
- GLMs and boosted regression trees have a `balanced` setting giving
  presences and absences the same total weight, recommended with
  background points (Barbet-Massin et al. 2012).
- The interface offers both: a buffer distance for GBIF background
  points, and a weighting checkbox on the GLM and BRT pages; the R-Code
  tab records them.

### Tuning model settings

- New `params` argument of
  [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
  to change the settings of a method: quadratic terms for GLMs, the
  regularization multiplier and feature classes of MaxEnt, tree
  complexity, learning rate and bag fraction of boosted regression
  trees, `mtry`, `ntree` and `nodesize` of random forests, and the cost
  `C` of SVMs. The defaults are the previous fixed settings, so results
  are unchanged.
- New
  [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
  compares settings by cross-validation, with the same folds as
  [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
  (spatial blocks included), and returns the best ones by mean AUC, TSS
  or Boyce index;
  [`sdmApp_tuning_grid()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tuning_grid.md)
  gives the default grid of each method.
- Model pages of the interface have a Tuning tab; the model is then
  fitted with the best settings, and the R-Code tab writes the tuning.
- Random forests, boosted regression trees and SVMs are now seeded, so
  fitting them twice gives the same results (and the R-Code script
  reproduces them exactly).

## sdmApp 0.1.0

### Breaking and infrastructure changes

- Dropped the archived `rgdal` and `rgeos` dependencies. `sdmApp` now
  relies on `raster` (\>= 3.6.3), which reaches GDAL, GEOS and PROJ
  through `terra`, so the package installs again on current R.
- Reworked `DESCRIPTION`: packages actually used by the exported
  functions moved to `Imports`; the modelling engines used only inside
  the shiny interface stay in `Suggests` and are checked at launch.
- `NAMESPACE` is now generated by roxygen2 from targeted `@importFrom`
  tags instead of a blanket `exportPattern()` and long `@import` lists.

### Uncertainty maps

- [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
  maps the uncertainty of a model: the standard deviation of its
  cross-validation fold models’ predictions, cell by cell
  (`uncertainty = TRUE` by default).
- [`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md)
  maps the disagreement between its members: the weighted standard
  deviation of their rescaled predictions (`uncertainty`) and the
  weighted share of members predicting presence (`agreement`, committee
  averaging, Araujo and New 2007).
- [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)
  maps the uncertainty of projections the same way: across fold models
  for a fit, across members (with their agreement) for an ensemble,
  often the largest source of uncertainty in climate change projections.
- The model, ensemble and projection pages of the interface offer these
  maps, as plots or GeoTIFF downloads.

### A scripting interface, and an R-Code tab covering every step

- The modelling workflow of the interface is now available from R, with
  new exported functions:
  [`sdmApp_read_layers()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_read_layers.md),
  [`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md),
  [`sdmApp_gbif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_gbif.md),
  [`sdmApp_background()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_background.md),
  [`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md),
  [`sdmApp_cmip6()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cmip6.md)
  for data;
  [`sdmApp_methods()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_methods.md),
  [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md),
  [`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md),
  [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md),
  [`sdmApp_importance()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_importance.md)
  and
  [`sdmApp_response()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_response.md)
  for models. Fits, ensembles and projections have print methods. The
  interface itself uses these functions.
- The R-Code tab now writes a script for every step run in the
  interface: data loading or download, thinning, projection layers,
  correlation and VIF, ENFA, spatial autocorrelation, spatial blocks,
  each fitted model, the ensemble and the projections, with the same
  settings and random seeds. Running the script gives the same results
  as the interface (this is tested). A checklist shows which steps the
  script includes, and models fitted before the occurrences changed are
  flagged.
- Spatial autocorrelation and spatial blocking now use a fixed seed, so
  they are reproducible.

### More algorithms, model interpretation and spatial thinning

- Two new algorithms in the interface: MaxEnt without Java, through the
  `maxnet` package (Phillips et al. 2017), with feature classes chosen
  from the number of presences as in MaxEnt’s auto features; and boosted
  regression trees through `gbm`, set up as recommended by Elith et al.
  (2008), with the number of trees chosen by internal cross-validation.
  Both are in Suggests; a model page explains how to install a missing
  package.
- Variable importance is now available for every model and for
  ensembles: a permutation importance (one minus the correlation between
  predictions before and after shuffling a predictor, as in biomod2),
  which can be compared across algorithms and downloaded as CSV.
  Response curves also work for ensembles.
- New
  [`sdmApp_thin()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_thin.md)
  thins occurrence records so that no two presences are closer than a
  given distance, with the `spThin` algorithm (it keeps as many records
  as the best of ten `spThin` replicates, several times faster). The
  occurrence data page can thin the presences, and the R-Code tab
  records it.

### Evaluation, ensembles, projection and data download

- New
  [`sdmApp_tss()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tss.md)
  (true skill statistic, Allouche et al. 2006) and
  [`sdmApp_boyce()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_boyce.md)
  (continuous Boyce index for presence-only evaluation, Hirzel et
  al. 2006), matching `dismo` and `ecospat` results.
- New
  [`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md)
  computes variance inflation factors and selects predictors stepwise
  (as `usdm::vifstep()`), shown in a new “Collinearity (VIF)” tab of the
  Correlation page.
- New
  [`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md)
  computes the multivariate environmental similarity surface (Elith et
  al. 2010) on `terra` rasters, matching
  [`dismo::mess()`](https://rdrr.io/pkg/dismo/man/mess.html).
- Cross-validation now evaluates every fold with the AUC, the maximum
  TSS and the Boyce index, and reports their mean and standard
  deviation. The maps use a model refitted on all the data, with the
  threshold maximising the TSS of the pooled out-of-fold predictions,
  instead of the model of the best fold.
- The “Combining model” idea is now a working Ensemble page: the fitted
  models are rescaled and averaged with weights from their mean AUC or
  TSS, and the ensemble is evaluated on out-of-fold predictions.
- Every model page and the ensemble have a Projection tab: projected
  suitability and presence/absence, change in suitability, range change
  (lost, gained, stable) with a summary table, and a MESS map of novel
  conditions.
- The Data Upload tab can download occurrences from GBIF (adding random
  background points as absences) and current and CMIP6 future
  bioclimatic variables from WorldClim 2.1; downloads are cached.
  Projection layers can also be loaded from files. The R-Code tab
  records these downloads.
- `rgbif` and `geodata` are added to Suggests and only needed for the
  downloads.

### Native ecological-niche factor analysis (CENFA no longer needed)

- New
  [`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md)
  computes the ecological-niche factor analysis (Hirzel et al. 2002) on
  `terra` rasters with presences given as `sf`, `SpatVector`, `Spatial*`
  or coordinates. It follows the formulation of Basille et al. (2008)
  and reproduces `CENFA::enfa()` to machine precision (marginality,
  specialization, eigenvalues and coefficients), about ten times faster
  on the example data.
- New
  [`sdmApp_enfa_plot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa_plot.md)
  draws the ENFA biplot with `ggplot2`, and
  [`sdmApp_broken_stick()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_broken_stick.md)
  counts significant factors (with an optional sequential rule following
  Jackson 1993).
- The shiny interface uses these functions, shows the overall
  marginality and specialization, and lets you plot any specialization
  axis.
- `CENFA` (archived from CRAN) and its `Remotes:` entry are gone, as is
  the last use of `sp`. Every dependency is now on CRAN, removing the
  cause of the 2021 archival.

### Shiny interface rewrite

- The interface now works on `terra` rasters and `sf` points throughout.
  It only converts to `raster`/`sp` when calling `CENFA`, which does not
  support the newer classes. Rasters are read with
  [`terra::rast()`](https://rspatial.github.io/terra/reference/rast.html)
  instead of `SSDM::load_var()`; layers with a different grid are
  aligned on the first one.
- The seven model pages (Bioclim, Domain, Mahalanobis, GLM, MaxEnt,
  Random Forest, SVM) share a single shiny module backed by one
  cross-validation function, replacing seven copy-pasted controllers.
- Models can be cross-validated on the spatial blocks built in the
  Spatial blocking tab. The “with spatial blocking” option was
  previously offered but not implemented.
- Fixed: the k-fold training and test sets were built with a recycled
  logical index, so models were trained and evaluated on the wrong
  points.
- Fixed: GLM maps and thresholds were on the log-odds scale; they are
  now probabilities.
- Fixed: loading a csv/txt occurrence file left an empty table (it was
  re-read with `nrows = 0`), and the decimal mark option was ignored.
- Fixed: only the Bioclim page had working download buttons; every model
  page now downloads its map (png, pdf or GeoTIFF), evaluation, response
  and variable importance plots.
- Fixed: the app state lived in `global.R`, so on a shared shiny-server
  all users saw the same data. State is now created per session.
- Fixed: the Spatial Analysis and Modeling menus shared one selection,
  so both opened on an empty page, and observers were re-registered on
  every render.
- Fixed: listing drives used `wmic`, which is removed from recent
  Windows 11 builds; the file choosers now use
  [`shinyFiles::getVolumes()`](https://rdrr.io/pkg/shinyFiles/man/getVolumes.html).
- The “Save Script” button now downloads the generated R script, which
  reloads the user’s data.
- Response curves and variable importance are drawn with `ggplot2` for
  every method; variable importance is shown for Random Forest and
  MaxEnt.
- Removed the “Combining model” button, which had no page behind it.
- Dropped the interface’s use of `SSDM`, `shinydashboard`, `shinyBS`,
  `rhandsontable`, `data.table`, `dplyr`, `tidyr` and `stringr`; `rJava`
  is now only needed for MaxEnt.
- The interface code is styled with `styler` and linted along with the
  rest of the package; its helpers and server are covered by tests.

### blockCV 3.0+ support

- [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
  now accepts the objects returned by
  [`blockCV::cv_spatial()`](https://rdrr.io/pkg/blockCV/man/cv_spatial.html)
  and the other `cv_*()` functions of blockCV 3.0 and later, while still
  accepting legacy `SpatialBlock` objects.
- The shiny interface’s “Spatial autocorrelation” and “Spatial blocking”
  tabs now call `cv_spatial_autocor()`, `cv_spatial()` and `cv_plot()`
  instead of `spatialAutoRange()`, `spatialBlock()` and
  `summarise_fold()`, which no longer exist in blockCV.
  `blockCV (>= 3.0.0)` is now required.

### New features

- [`sdmApp_PA()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_PA.md),
  [`sdmApp_RasterPlot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_RasterPlot.md),
  [`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
  and
  [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
  accept
  [`terra::SpatRaster`](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  objects as well as `raster` objects.

### Fixes

- The `theme` argument of
  [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
  is honoured again. `global.R` checked for a shiny option
  (`sdmAppInvoked`) that
  [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
  never set, so the deployment defaults always overwrote the chosen
  theme and referenced a non-existent JavaScript file.

- [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
  restores the global [`options()`](https://rdrr.io/r/base/options.html)
  it changes once the app stops, rejects non-positive or vector
  `maxRequestSize` values instead of silently replacing them, validates
  `debug`, and lets `...` override `launch.browser`.

- [`sdmApp_PA()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_PA.md)
  labels presence and absence by value rather than by position, so a
  raster holding only presences is no longer shown as “Absence”;
  non-binary rasters are rejected.

- [`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
  checks that both rasters share extent, resolution and CRS.

- [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
  rejects fold index 0 and non-integer indices, colours points by the
  column the folds were built on (instead of the first column), and uses
  `linewidth` for block outlines.

- `stringr` and `sp`, used by the shiny interface, are declared in
  `Suggests` and checked at launch; unused `graphics` import removed;
  invalid placeholder ORCID removed from `DESCRIPTION`.

- [`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
  no longer calls itself recursively and builds the shiny app only once.
  It validates `theme` and `maxRequestSize` up front and stops with an
  informative message listing any missing suggested packages.

- Replaced the deprecated
  [`ggplot2::aes_string()`](https://ggplot2.tidyverse.org/reference/aes_.html)
  with `aes()` and `.data[[ ]]` across the mapping helpers.

- Replaced `guides(fill = FALSE)` with `guides(fill = "none")`.

- Replaced fragile `class(x) == "SpatialBlock"` comparisons with
  [`inherits()`](https://rdrr.io/r/base/class.html).

- Added input validation to
  [`sdmApp_PA()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_PA.md),
  [`sdmApp_RasterPlot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_RasterPlot.md),
  [`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
  and
  [`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md).

### Testing and CI

- Replaced the placeholder unit tests with real tests that exercise the
  exported functions against the bundled example data.
- Rebuilt the GitHub Actions workflows (`R-CMD-check`, `pkgdown`,
  `test-coverage`, `lint`) on `r-lib/actions` v2 and current runners.
  The lint workflow now lives in `.github/workflows/` (it previously sat
  at the repository root and never ran) and is configured by `.lintr`.

## sdmApp 0.0.2

CRAN release: 2021-07-07

- First public version.
