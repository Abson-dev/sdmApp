# A complete modelling workflow in R

Everything the sdmApp interface does is available from R. This vignette
walks through a complete species distribution modelling workflow with
the exported functions, explaining why each step matters. The interface
writes the same kind of script in its R-Code tab, for every step you run
there.

| Step | Functions |
|----|----|
| Data | [`sdmApp_read_layers()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_read_layers.md), [`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md), [`sdmApp_gbif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_gbif.md), [`sdmApp_background()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_background.md), [`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md), [`sdmApp_cmip6()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cmip6.md), [`sdmApp_thin()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_thin.md) |
| Screening predictors | [`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md), [`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md) |
| Cross-validation folds | [`blockCV::cv_spatial()`](https://rdrr.io/pkg/blockCV/man/cv_spatial.html), [`sdmApp_cluster_folds()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cluster_folds.md) |
| Settings | [`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md), [`sdmApp_tuning_grid()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tuning_grid.md) |
| Fitting and evaluation | [`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md), [`sdmApp_null()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_null.md) |
| Interpretation | [`sdmApp_importance()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_importance.md), [`sdmApp_response()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_response.md) |
| Ensembles and projections | [`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md), [`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md), [`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md) |

The example models *Faidherbia albida*, a key agroforestry tree of the
Sahel, in the Niakhar area of Senegal, with the data shipped with the
package. The code runs in about a minute.

``` r

library(sdmApp)
```

## Data

### Environmental layers and occurrences

[`sdmApp_read_layers()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_read_layers.md)
reads raster files into one `SpatRaster`, aligning layers that do not
share the grid of the first one.
[`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md)
turns a table into presence (1) / absence (0) points.

``` r

files <- system.file("extdata",
  c("bio1.tif", "bio4.tif", "bio12.tif", "bio15.tif", "Elev.tif"),
  package = "sdmApp"
)
env <- sdmApp_read_layers(files)
names(env)
#> [1] "bio1"  "bio4"  "bio12" "bio15" "Elev"

table <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
  package = "sdmApp"
))
set.seed(1)
table <- table[sample(nrow(table), 600), ]
occ <- sdmApp_occurrences(table, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
  crs = terra::crs(env)
)
table(occ$Faidherbia.albida)
#> 
#>   0   1 
#> 357 243
```

These are presence/absence survey data. With presence-only records, such
as occurrences downloaded from GBIF, background points stand in for
absences. Where they are drawn matters: drawing them near the presences
(`buffer`, in km) or in proportion to sampling effort (`bias`, for
example the density of records of related species) reduces the effect of
sampling bias, and weighting presences and background equally
(`balanced = TRUE`) keeps the background from swamping the presences:

``` r

env <- sdmApp_worldclim(
  extent = c(-17.6, -11.3, 12.2, 16.8), res = 10, path = tempdir()
)
presence <- sdmApp_gbif("Faidherbia albida",
  extent = c(-17.6, -11.3, 12.2, 16.8)
)
presence <- terra::crds(terra::project(
  terra::vect(presence, geom = c("lon", "lat"), crs = "EPSG:4326"),
  terra::crs(env)
))
occ_table <- sdmApp_background(presence, env,
  n = 2000, species = "Faidherbia albida", buffer = 100
)
occ <- sdmApp_occurrences(occ_table, "x", "y", "Faidherbia.albida",
  crs = terra::crs(env)
)
# Thin clustered presences, keeping no two closer than 5 km.
occ <- sdmApp_thin(occ, distance = 5, column = "Faidherbia.albida")
```

### Screening predictors

Strongly correlated predictors make models unstable and their
projections unreliable.
[`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md)
removes, one at a time, the predictor with the highest variance
inflation factor until all are below a threshold:

``` r

vif <- sdmApp_vif(env, threshold = 10)
vif
#>   variable      vif vif_selected keep removed_at_step
#> 1     bio1 3.004502     3.004502 TRUE              NA
#> 2     bio4 1.251924     1.251924 TRUE              NA
#> 3    bio12 4.357795     4.357795 TRUE              NA
#> 4    bio15 4.279763     4.279763 TRUE              NA
#> 5     Elev 2.557907     2.557907 TRUE              NA
env <- env[[vif$variable[vif$keep]]]
```

## Cross-validation folds

Models are evaluated on points left out of their fitting. How these
points are chosen decides what the evaluation measures:

- **random folds** test interpolation, and are optimistic when points
  are spatially autocorrelated;
- **spatial blocks** test transfer to new places;
- **environmental clusters** test transfer to new conditions, which is
  what projecting to a future climate requires (Roberts et al. 2017).

blockCV builds spatial blocks, seeded with
[`set.seed()`](https://rdrr.io/r/base/Random.html).
[`sdmApp_cluster_folds()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cluster_folds.md)
builds environmental clusters with blockCV, seeds them, and handles
points without predictor values (for example on coasts), which get no
fold:

``` r

set.seed(1994)
spatial <- blockCV::cv_spatial(occ,
  column = "Faidherbia.albida", r = env,
  size = 3000, k = 3, biomod2 = FALSE, plot = FALSE, progress = FALSE,
  report = FALSE
)
clusters <- sdmApp_cluster_folds(occ, env, "Faidherbia.albida", k = 3)
```

## Choosing the settings

Default settings can over- or under-fit.
[`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
compares settings by cross-validation, here on the spatial blocks, so
that the chosen settings are those that transfer best to new places:

``` r

tuning <- sdmApp_tune(env, occ, "Faidherbia.albida",
  method = "rf", fold_ids = spatial$folds_ids,
  grid = expand.grid(mtry = 1:2, nodesize = c(5, 20))
)
tuning
#> sdmApp tuning: Random Forest - 4 settings compared by mean AUC 
#> 
#>  mtry nodesize   auc  auc_sd   tss  tss_sd boyce boyce_sd
#>     1       20 0.559 0.00213 0.175 0.02718 0.274    0.700
#>     2       20 0.553 0.00906 0.163 0.00842 0.202    0.559
#>     1        5 0.545 0.00644 0.149 0.00517 0.360    0.698
#>     2        5 0.540 0.01595 0.126 0.03899 0.184    0.617
#> 
#> Best settings: mtry = 1, nodesize = 20
```

[`sdmApp_tuning_grid()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tuning_grid.md)
gives the default grid of each method, and `cores = 4` compares the
settings on four CPU cores.

## Fitting and evaluating models

[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
cross-validates a model, reports the AUC, the maximum true skill
statistic (TSS) and the continuous Boyce index of every fold, and fits
the final model on all the data:

``` r

rf <- sdmApp_fit(env, occ, "Faidherbia.albida",
  method = "rf", fold_ids = spatial$folds_ids, params = tuning$best
)
rf
#> sdmApp model: Random Forest for Faidherbia.albida 
#> Predictors: bio1, bio4, bio12, bio15, Elev 
#> 243 presences and 357 absences; 3 spatial cross-validation folds
#> 
#>        Metric  Mean      SD
#> 1         AUC 0.559 0.00213
#> 2   TSS (max) 0.175 0.02718
#> 3 Boyce index 0.274 0.70007
#> 
#> Threshold (maximum TSS): 0.445
glm <- sdmApp_fit(env, occ, "Faidherbia.albida",
  method = "glm", fold_ids = spatial$folds_ids,
  params = list(quadratic = TRUE)
)
```

The same model scores differently with different folds: random folds are
the most optimistic and environmental clusters the strictest test:

``` r

random <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
  k = 3, params = list(quadratic = TRUE), uncertainty = FALSE
)
environmental <- sdmApp_fit(env, occ, "Faidherbia.albida", "glm",
  fold_ids = clusters$folds_ids, params = list(quadratic = TRUE),
  uncertainty = FALSE
)
c(
  random = mean(random$auc), spatial = mean(glm$auc),
  environmental = mean(environmental$auc)
)
#>        random       spatial environmental 
#>     0.5745772     0.5520836     0.5007716
```

Random folds are optimistic partly because of spatial sorting bias
(Hijmans 2012): their test presences lie close to training presences, so
a model can score well by distance alone.
[`sdmApp_ssb()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ssb.md)
measures it for each fold; values well below 1 signal an inflated AUC:

``` r

sdmApp_ssb(random)$ssb
#> [1] 0.7307818 1.1174901 0.7132950
sdmApp_ssb(glm)$ssb
#> [1] 0.9374699 0.9365581 0.9144152
```

### Is the model better than chance?

A modest AUC can arise by chance, especially with few or clustered
points.
[`sdmApp_null()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_null.md)
refits the model on shuffled presence/absence labels, with the same
settings and folds, and compares (Raes and ter Steege 2007):

``` r

sdmApp_null(glm, n = 19)
#> sdmApp null models: Generalized Linear Models - 19 models fitted on shuffled presence/absence labels
#> 
#>       metric observed null_mean null_sd     z p_value  n
#>          AUC    0.552    0.4865  0.0362  1.81    0.05 19
#>    TSS (max)    0.144    0.0714  0.0328  2.21    0.05 19
#>  Boyce index   -0.129   -0.0710  0.3428 -0.17    0.55 19
#> 
#> p_value: share of null models scoring at least as well.
```

The p-value is the share of null models scoring at least as well as the
model; with 19 null models it cannot be below 0.05, so use 99 or more
for a real study.

## Interpreting a model

[`sdmApp_importance()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_importance.md)
measures how much the predictions change when each predictor is
shuffled, the same way for every method, so models can be compared.
[`sdmApp_response()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_response.md)
gives the response curves; partial dependence curves
(`type = "partial"`) average the predictions over the observed data,
which suits models with interactions such as random forests:

``` r

sdmApp_importance(rf)
#>   variable importance percent
#> 1     bio1     0.1703    21.7
#> 2     bio4     0.1011    12.9
#> 3    bio12     0.2759    35.1
#> 4    bio15     0.0908    11.6
#> 5     Elev     0.1477    18.8
curves <- sdmApp_response(rf, type = "partial")
by_variable <- split(curves, curves$variable)
op <- graphics::par(mfrow = c(1, length(by_variable)), mar = c(4, 4, 1, 1))
for (v in names(by_variable)) {
  graphics::plot(prediction ~ value,
    data = by_variable[[v]], type = "l",
    xlab = v, ylab = "Suitability"
  )
}
```

![](workflow_files/figure-html/interpret-1.png)

``` r

graphics::par(op)
```

## Ensembles, projections and uncertainty

[`sdmApp_ensemble()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_ensemble.md)
averages the models, weighted by their cross-validated skill. Its
`uncertainty` map shows where the models disagree, and its `agreement`
map the share of models predicting presence:

``` r

ensemble <- sdmApp_ensemble(list(glm, rf), weight = "tss")
ensemble
#> sdmApp ensemble for Faidherbia.albida 
#> 
#>                      Model Mean AUC Mean TSS Weight
#>  Generalized Linear Models    0.552    0.144  0.452
#>              Random Forest    0.559    0.175  0.548
#> 
#> Out-of-fold evaluation:
#>       Metric Value
#>          AUC 0.558
#>    TSS (max) 0.140
#>  Boyce index 0.253
op <- graphics::par(mfrow = c(1, 2))
terra::plot(ensemble$prediction, main = "Suitability")
terra::plot(ensemble$uncertainty, main = "Uncertainty (SD)")
```

![](workflow_files/figure-html/ensemble-1.png)

``` r

graphics::par(op)
```

[`sdmApp_project()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_project.md)
predicts on other layers, for example a future climate from
[`sdmApp_cmip6()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_cmip6.md).
Here a hypothetical climate 0.3 degrees warmer and 5% drier:

``` r

future <- env
future[["bio1"]] <- future[["bio1"]] + 0.3
if ("bio12" %in% names(future)) {
  future[["bio12"]] <- future[["bio12"]] * 0.95
}
projection <- sdmApp_project(ensemble, future)
projection
#> sdmApp projection: prediction, presence_absence, mess, novel_percent, uncertainty, agreement, change, range_change, range_summary 
#>                   Measure  Value
#>     Current range (cells)   4601
#>   Projected range (cells)   1496
#>              Lost (cells)   4047
#>            Gained (cells)    942
#>            Stable (cells)    554
#>          Range change (%)  -67.5
#>       Current range (km2)  238.1
#>     Projected range (km2)   77.5
#>                Lost (km2)  209.4
#>              Gained (km2)   48.8
#>              Stable (km2)   28.7
#>  Range change (% of area)  -67.5
#> Area with novel conditions (MESS < 0): 100%
op <- graphics::par(mfrow = c(1, 2))
terra::plot(projection$range_change, main = "Range change")
terra::plot(projection$mess, main = "Novel conditions (MESS)")
```

![](workflow_files/figure-html/projection-1.png)

``` r

graphics::par(op)
```

Cells with negative MESS values have conditions outside those the models
were fitted on: predictions there are extrapolations, to be read with
care, as is the projection’s own `uncertainty` map. Here the study area
is small and its climate varies little, so even this modest change takes
every cell beyond the fitted conditions: the projected range change is
an extrapolation, which is exactly what the MESS map is there to reveal.
Fitting models over the species’ whole range, rather than a small area,
avoids this.

## Reproducibility

Every random step is seeded (`seed` arguments, default 1994), so running
this script again, or with a different number of cores, gives the same
results. In the interface, the R-Code tab writes such a script for every
step you run, and can download an HTML report of the analysis with its
results and maps.

For publications,
[`sdmApp_odmap()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_odmap.md)
starts the ODMAP protocol (Zurell et al. 2020), the standard for
reporting species distribution models. It fills in what the models tell
and lists what only the authors know, which can be given with `info` or
completed later in a spreadsheet:

``` r

odmap <- sdmApp_odmap(ensemble, projection, info = c(
  o_location_1 = "Niakhar, Senegal",
  o_bio_2 = "presence/absence"
))
odmap[odmap$section == "Assessment", c("element", "Value")]
#>                           element
#> 73   Performance on training data
#> 74 Performance on validation data
#> 75       Performance on test data
#> 76                Response shapes
#> 77               Expert judgement
#>                                                                                                                                                                                                                                                                                                         Value
#> 73                                                                                                                                                                                                                                                                                                           
#> 74 Mean across folds. Generalized Linear Models: AUC 0.552 (SD 0.054), TSS 0.144 (SD 0.065), Boyce index -0.129 (SD 0.577); Random Forest: AUC 0.559 (SD 0.002), TSS 0.175 (SD 0.027), Boyce index 0.274 (SD 0.700); Ensemble (pooled out-of-fold predictions): AUC 0.558, TSS (max) 0.140, Boyce index 0.253
#> 75                                                                                                                                                                                                                                                                                                           
#> 76                                                                                                                                                                                                                                                                                                           
#> 77
sum(odmap$Value == "")
#> [1] 57
```

## References

Hijmans, R. J. (2012). Cross-validation of species distribution models:
removing spatial sorting bias and calibration with a null model.
*Ecology*, 93, 679–688.
[doi:10.1890/11-0826.1](https://doi.org/10.1890/11-0826.1)

Raes, N. and ter Steege, H. (2007). A null-model for significance
testing of presence-only species distribution models. *Ecography*, 30,
727–736.
[doi:10.1111/j.2007.0906-7590.05041.x](https://doi.org/10.1111/j.2007.0906-7590.05041.x)

Roberts, D. R., Bahn, V., Ciuti, S., et al. (2017). Cross-validation
strategies for data with temporal, spatial, hierarchical, or
phylogenetic structure. *Ecography*, 40, 913–929.
[doi:10.1111/ecog.02881](https://doi.org/10.1111/ecog.02881)

Zurell, D., Franklin, J., Koenig, C., et al. (2020). A standard protocol
for reporting species distribution models. *Ecography*, 43, 1261–1277.
[doi:10.1111/ecog.04960](https://doi.org/10.1111/ecog.04960)
