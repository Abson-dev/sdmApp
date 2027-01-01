# Getting started with sdmApp

## Introduction

`sdmApp` is an R package containing a Shiny application that lets
non-expert R users model species distribution. It brings a reproducible
workflow for species distribution modelling into a single, user-friendly
environment. `sdmApp` takes raster data (in any format supported by the
`terra` package) and species occurrence data (several formats supported)
as input, and provides an interactive graphical user interface (GUI).

This vignette has two parts. The first shows the small set of mapping
helpers that `sdmApp` exports, using the example data bundled with the
package, so that you can reproduce every figure below on your own
machine. The second describes the graphical interface and the data it
expects.

The main features of the GUI are:

- uploading data (raster predictors and species occurrence files);
- viewing the correlation between raster predictors;
- selecting species predictors with an ecological-niche factor analysis;
- applying spatial blocking for cross-validation, based on the
  [blockCV](https://CRAN.R-project.org/package=blockCV) package;
- fitting species distribution models with or without a spatial blocking
  strategy;
- exporting results;
- staying reproducible by downloading the underlying R code.

The GUI is built around five main windows, selectable from the
navigation bar at the top of the screen. Some of these windows start
empty and fill in once raster and species occurrence data have been
uploaded.

## Installation

`sdmApp` is not currently on CRAN, so install it from GitHub.

``` r

# install.packages("remotes")
remotes::install_github("Abson-dev/sdmApp", dependencies = TRUE)
```

To use the Java MaxEnt model you additionally need a Java JDK (\>= 8)
and the `rJava` package. Recent versions of `dismo` ship the
`maxent.jar` file themselves. The `maxnet` version of MaxEnt needs no
Java.

Everything shown in this vignette works without Java.

``` r

library(sdmApp)
```

## Launching the interface

A single call starts the application in your browser:

``` r

sdmApp()
```

[`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
accepts a few arguments. `maxRequestSize` sets the largest upload
accepted, in megabytes. `theme` selects the style sheet, one of `"IHSN"`
(the default), `"yeti"`, `"journal"` or `"flatly"`. Setting
`shiny.server = TRUE` returns the application as an object rather than
launching it, which is what you want when deploying behind shiny-server.

``` r

# accept uploads up to 200 MB and use the flatly theme
sdmApp(maxRequestSize = 200, theme = "flatly")

# return the app object instead of running it
app <- sdmApp(shiny.server = TRUE)
```

Before starting,
[`sdmApp()`](https://abson-dev.github.io/sdmApp/reference/sdmApp.md)
checks that the modelling engines it relies on are installed, and stops
with a message naming any that are missing. This avoids a cryptic
failure halfway through a session.

## The bundled example data

The package ships a small extract of the Niakhar study area in Senegal.

### Occurrence data

`Niakhar.csv` holds 9258 georeferenced trees scored for three species,
*Faidherbia albida*, *Balanites aegyptiaca* and *Anogeissus leiocarpus*
(Ndao et al., 2019). The same table is also provided as `.xlsx`, `.dta`,
`.sav` and `.sas7bdat` so that you can practise uploading each format
through the GUI.

The file is semicolon separated and uses a comma as decimal mark, so it
must be read with
[`read.csv2()`](https://rdrr.io/r/utils/read.table.html) rather than
[`read.csv()`](https://rdrr.io/r/utils/read.table.html).

``` r

occ_file <- system.file("extdata", "Niakhar.csv", package = "sdmApp")
occ <- utils::read.csv2(occ_file)

str(occ)
#> 'data.frame':    9258 obs. of  5 variables:
#>  $ X_WGS84              : num  -16.4 -16.4 -16.4 -16.4 -16.4 ...
#>  $ Y_WGS84              : num  14.6 14.6 14.6 14.6 14.6 ...
#>  $ Faidherbia.albida    : int  1 1 1 1 1 1 1 0 0 0 ...
#>  $ Balanites.aegyptiaca : int  0 0 0 0 0 0 0 0 0 1 ...
#>  $ Anogeissus.leiocarpus: int  0 0 0 0 0 0 0 0 0 0 ...
```

The first two columns are longitude and latitude in WGS 84. The
remaining three are binary presence indicators, one per species.

``` r

colSums(occ[, 3:5])
#>     Faidherbia.albida  Balanites.aegyptiaca Anogeissus.leiocarpus 
#>                  3872                  1017                   810
```

For any spatial work, turn the table into an `sf` object. The bundled
rasters are in geographic coordinates, so no reprojection is needed.

``` r

pa_data <- sf::st_as_sf(occ, coords = c("X_WGS84", "Y_WGS84"), crs = 4326)
pa_data[1:3, ]
#> Simple feature collection with 3 features and 3 fields
#> Geometry type: POINT
#> Dimension:     XY
#> Bounding box:  xmin: -16.36178 ymin: 14.6336 xmax: -16.36167 ymax: 14.63375
#> Geodetic CRS:  WGS 84
#>   Faidherbia.albida Balanites.aegyptiaca Anogeissus.leiocarpus
#> 1                 1                    0                     0
#> 2                 1                    0                     0
#> 3                 1                    0                     0
#>                     geometry
#> 1  POINT (-16.36169 14.6336)
#> 2 POINT (-16.36178 14.63363)
#> 3 POINT (-16.36167 14.63375)
```

### Environmental variables

The package bundles 34 raster predictors relating to **bioclimatic
drivers**, **soil properties**, **water productivity**, **vegetation
phenology and productivity** and **watershed topography**. In the
original study the predictors were set on a common projection (WGS 84,
UTM zone 28N), cropped to a common extent and resampled to a common
resolution of 250 m. The extract distributed with the package is aligned
on a common grid of 93 by 91 cells in geographic coordinates
(EPSG:4326).

``` r

files <- list.files(
  system.file("extdata", package = "sdmApp"),
  pattern = "\\.tif$", full.names = FALSE
)
length(files)
#> [1] 34
head(files, 10)
#>  [1] "AETI.tif"  "bio1.tif"  "bio10.tif" "bio11.tif" "bio12.tif" "bio13.tif"
#>  [7] "bio15.tif" "bio16.tif" "bio17.tif" "bio18.tif"
```

Load one of them, the actual evapotranspiration and interception layer:

``` r

r <- terra::rast(system.file("extdata", "AETI.tif", package = "sdmApp"))
r
#> class       : SpatRaster
#> size        : 91, 93, 1  (nrow, ncol, nlyr)
#> resolution  : 0.002083333, 0.002083333  (x, y)
#> extent      : -16.54214, -16.34839, 14.44958, 14.63916  (xmin, xmax, ymin, ymax)
#> coord. ref. : lon/lat WGS 84 (EPSG:4326)
#> source      : AETI.tif
#> name        :        AETI
#> min value   : 2182.308105
#> max value   : 5578.129883
```

#### Bioclimatic variables

Bioclimatic variables are derived from monthly temperature and rainfall
values to produce more biologically meaningful predictors. They capture
annual trends (mean annual temperature, annual precipitation),
seasonality (annual range in temperature and precipitation) and extreme
or limiting factors (temperature of the coldest and warmest month,
precipitation of the wettest and driest quarters). They were extracted
from the WorldClim database version 2 and are averages for the years
1970 to 2000 (Fick and Hijmans, 2017).

#### Soil properties

Seven soil property variables come from the ISRIC World Soil Information
portal, produced by the Africa Soil Information Service (AfSIS) project.
More than 85 thousand samples, from over 28 thousand sampling locations
and covering 1950 to 2012, were used for the spatial predictions (Hengl
et al., 2015).

#### Water productivity

Two water productivity variables were retrieved from the FAO WaPOR
database. Net biomass water productivity (NBWP) expresses total biomass
production in relation to the volume of water beneficially consumed
through canopy transpiration over the year, net of soil evaporation.
Actual evapotranspiration and interception (AETI) is the sum of soil
evaporation, canopy transpiration and interception, that is the rainfall
intercepted by leaves and evaporated directly from their surface (FAO,
2020). Both are agrometeorological variables useful for monitoring how
effectively vegetation converts water into biomass (NBWP) and for
analysing the soil-air interface and plant functioning (AETI).

#### Vegetation phenology and productivity

Agroforestry systems are landscapes shaped by interactions between
crops, trees and cropping practices. Two phenological metrics related to
the cropping season were therefore included, derived from 16-day MODIS
NDVI time series (MOD13Q1) using the TIMESAT software (Eklundh and
Jonsson, 2011).

#### Watershed topography

Topographic variables were derived with the Soil and Water Assessment
Tool (SWAT) from the 30 m NASA SRTM digital elevation model. The SWAT
watershed delineator was used to extract 69 sub-basins within the study
area, in a vector file whose attribute table carries the topographic
variable values (Winchell et al., 2010).

## Working with the exported functions

The mapping functions of `sdmApp` are deliberately small: each takes a
raster (or a set of folds) and, except for
[`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md),
returns a `ggplot` object that you can further customise with the usual
`ggplot2` grammar.

### Plotting a continuous raster

[`sdmApp_RasterPlot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_RasterPlot.md)
samples the layer on a regular grid, so it stays fast on large rasters,
and draws it with a terrain colour ramp.

``` r

sdmApp_RasterPlot(r)
```

![](sdmApp_files/figure-html/raster-plot-1.png)

Because the result is an ordinary `ggplot` object, you can adjust it:

``` r

sdmApp_RasterPlot(r) +
  ggplot2::labs(subtitle = "Niakhar, Senegal")
```

![](sdmApp_files/figure-html/raster-plot-custom-1.png)

### Plotting a presence/absence surface

[`sdmApp_PA()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_PA.md)
expects a binary raster and maps absence in red and presence in green.
Here we threshold the AETI layer to build one.

``` r

pa <- r > 4000
names(pa) <- "AETI above 4000"

sdmApp_PA(pa)
```

![](sdmApp_files/figure-html/pa-plot-1.png)

### Masking a probability surface

A species distribution model produces a probability of occurrence
surface.
[`sdmApp_TimesRasters()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_TimesRasters.md)
multiplies it by a presence/absence surface, so that only the cells
predicted as presence keep their probability. The name of the first
raster is carried over to the result.

``` r

prob <- r / terra::global(r, "max", na.rm = TRUE)[[1]]
names(prob) <- "probability of occurrence"

masked <- sdmApp_TimesRasters(prob, pa)
names(masked)
#> [1] "probability of occurrence"

sdmApp_RasterPlot(masked)
```

![](sdmApp_files/figure-html/times-rasters-1.png)

Every exported function validates its inputs, so a mistake fails early
and with a readable message rather than deep inside `ggplot2`:

``` r

sdmApp_TimesRasters(1, 2)
#> Error:
#> ! 'x' and 'y' must both be SpatRaster objects (or both Raster* objects).
```

### Selecting predictors with an ecological-niche factor analysis

The ecological-niche factor analysis (ENFA, Hirzel et al., 2002)
compares the conditions where the species occurs with those available in
the whole study area. It summarises the difference along one axis of
*marginality* (how far the species’ optimum is from the average
conditions) and several axes of *specialization* (how much narrower the
range of conditions used by the species is).
[`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md)
follows the formulation of Basille et al. (2008) and returns the same
results as the `CENFA` package (Rinnan and Lawler, 2019).

``` r

env <- terra::rast(system.file("extdata",
  c("bio1.tif", "bio12.tif", "Elev.tif", "CLYPPT.tif", "SNDPPT.tif"),
  package = "sdmApp"
))
presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]

enfa <- sdmApp_enfa(env, presence)
enfa
#> Ecological-niche factor analysis
#> 
#> Presence cells:    722 
#> Marginality:       0.295 
#> Specialization:    1.04 
#> Significant factors (broken stick): 3 
#> 
#> Coefficients:
#>          Marg Spec1  Spec2  Spec3  Spec4
#> bio1   -0.040 0.458 -0.132  0.357  0.079
#> bio12   0.120 0.489 -0.458 -0.511 -0.205
#> Elev   -0.100 0.649  0.419 -0.369 -0.212
#> CLYPPT -0.149 0.215 -0.764  0.441 -0.776
#> SNDPPT  0.197 0.288 -0.112  0.530 -0.552
```

Predictors with large absolute coefficients on the marginality (`Marg`)
and on the first specialization factors drive the niche, and are good
candidates for the models. The biplot shows the species habitat (grey)
within the available habitat (white), with the predictors as arrows:

``` r

sdmApp_enfa_plot(enfa)
```

![](sdmApp_files/figure-html/enfa-plot-1.png)

### Thinning clustered occurrences

Occurrence records are often clustered where sampling effort was high
(near roads, villages or field stations), which biases models towards
these conditions.
[`sdmApp_thin()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_thin.md)
removes presences until none is closer than a given distance to another
one, with the algorithm of the `spThin` package (Aiello-Lammens et al.,
2015); absences are kept:

``` r

occ_sf <- sf::st_as_sf(occ, coords = c("X_WGS84", "Y_WGS84"), crs = 4326)
thinned <- sdmApp_thin(occ_sf, distance = 1, column = "Faidherbia.albida")
table(thinned$Faidherbia.albida)
#> 
#>    0    1 
#> 5386  170
```

### Screening collinear predictors

Strongly correlated predictors make model coefficients unstable and
projections unreliable (Dormann et al., 2013).
[`sdmApp_vif()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_vif.md)
computes the variance inflation factor of each predictor and removes,
one at a time, the predictor with the highest value until all are below
a threshold:

``` r

clim <- terra::rast(system.file("extdata",
  c("bio1.tif", "bio5.tif", "bio6.tif", "bio12.tif", "Elev.tif"),
  package = "sdmApp"
))
sdmApp_vif(clim, threshold = 10)
#>   variable       vif vif_selected  keep removed_at_step
#> 1     bio1 15.832398           NA FALSE               1
#> 2     bio5 12.418249     1.277268  TRUE              NA
#> 3     bio6 14.271561     4.624736  TRUE              NA
#> 4    bio12  5.356767     5.285441  TRUE              NA
#> 5     Elev  2.791901     2.569828  TRUE              NA
```

### Evaluating predictions

Two complementary measures are provided. The true skill statistic
([`sdmApp_tss()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tss.md),
Allouche et al., 2006) needs presences and absences; the continuous
Boyce index
([`sdmApp_boyce()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_boyce.md),
Hirzel et al., 2006) only needs presences, compared with the whole study
area. Here we evaluate a crude “model”, the standardised annual
rainfall, as a predictor of *Faidherbia albida*:

``` r

suitability <- (env[["bio12"]] - terra::global(env[["bio12"]], "min")[[1]]) /
  diff(as.numeric(terra::minmax(env[["bio12"]])))
xy <- as.matrix(occ[, c("X_WGS84", "Y_WGS84")])
at_points <- terra::extract(suitability, xy)[, 1]

sdmApp_tss(
  presence = at_points[occ$Faidherbia.albida == 1],
  absence = at_points[occ$Faidherbia.albida == 0]
)$tss
#> [1] 0.02239094
sdmApp_boyce(suitability, xy[occ$Faidherbia.albida == 1, ])$boyce
#> [1] 0.07116712
```

In the GUI, every model is cross-validated and these measures, with the
AUC, are reported for each fold. Each model and the ensemble also get
response curves and a permutation importance of the predictors (Thuiller
et al., 2009), computed the same way for every algorithm so that models
can be compared.

### Novel conditions when projecting

A model projected to another time or place is only reliable where the
conditions resemble those it was fitted on.
[`sdmApp_mess()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_mess.md)
maps the multivariate environmental similarity surface (Elith et al.,
2010): negative values flag conditions outside the reference range. Here
the reference is the conditions at the occurrence points, and the
“projection” is a climate 0.3 degrees warmer:

``` r

reference <- terra::extract(env[[c("bio1", "bio12")]], xy)
warmer <- env[[c("bio1", "bio12")]]
warmer[["bio1"]] <- warmer[["bio1"]] + 0.3
terra::plot(sdmApp_mess(warmer, reference), main = "MESS")
```

![](sdmApp_files/figure-html/mess-1.png)

### Modelling from R

A complete scripted workflow, from data to projections, is described in
[`vignette("workflow", package = "sdmApp")`](https://abson-dev.github.io/sdmApp/articles/workflow.md);
here is a short example.

Everything the interface does is also available from R. Here two models
are fitted on a sample of the occurrences, with 3-fold cross-validation,
combined into an ensemble and projected to a climate 1 degree warmer:

``` r

set.seed(1)
sample_occ <- sdmApp_occurrences(occ[sample(nrow(occ), 600), ],
  "X_WGS84", "Y_WGS84", "Faidherbia.albida",
  crs = terra::crs(env)
)
predictors <- env[[c("bio1", "bio12")]]
glm <- sdmApp_fit(predictors, sample_occ, "Faidherbia.albida",
  method = "glm", k = 3
)
glm
#> sdmApp model: Generalized Linear Models for Faidherbia.albida 
#> Predictors: bio1, bio12 
#> 243 presences and 357 absences; 3 random cross-validation folds
#> 
#>        Metric   Mean     SD
#> 1         AUC 0.6040 0.0463
#> 2   TSS (max) 0.2048 0.0617
#> 3 Boyce index 0.0473 0.1868
#> 
#> Threshold (maximum TSS): 0.385
sdmApp_importance(glm)
#>   variable importance percent
#> 1     bio1     0.3083    23.9
#> 2    bio12     0.9810    76.1

# Random forest, with settings chosen by cross-validation
tuning <- sdmApp_tune(predictors, sample_occ, "Faidherbia.albida",
  method = "rf", k = 3
)
tuning
#> sdmApp tuning: Random Forest - 4 settings compared by mean AUC 
#> 
#>  mtry nodesize   auc auc_sd   tss tss_sd boyce boyce_sd
#>     2       20 0.614 0.0252 0.217 0.0457 0.285    0.239
#>     1       20 0.608 0.0250 0.214 0.0390 0.287    0.116
#>     2        5 0.596 0.0206 0.198 0.0279 0.437    0.164
#>     1        5 0.595 0.0210 0.194 0.0481 0.397    0.228
#> 
#> Best settings: mtry = 2, nodesize = 20
rf <- sdmApp_fit(predictors, sample_occ, "Faidherbia.albida",
  method = "rf", k = 3, params = tuning$best
)
ensemble <- sdmApp_ensemble(list(glm, rf), weight = "auc")
ensemble
#> sdmApp ensemble for Faidherbia.albida 
#> 
#>                      Model Mean AUC Mean TSS Weight
#>  Generalized Linear Models    0.604    0.205  0.496
#>              Random Forest    0.614    0.217  0.504
#> 
#> Out-of-fold evaluation:
#>       Metric Value
#>          AUC 0.617
#>    TSS (max) 0.205
#>  Boyce index 0.319

warmer <- predictors
warmer[["bio1"]] <- warmer[["bio1"]] + 1
projection <- sdmApp_project(ensemble, warmer)
projection
#> sdmApp projection: prediction, presence_absence, mess, novel_percent, uncertainty, agreement, change, range_change, range_summary 
#>                   Measure  Value
#>     Current range (cells)   4375
#>   Projected range (cells)   8463
#>              Lost (cells)      0
#>            Gained (cells)   4088
#>            Stable (cells)   4375
#>          Range change (%)   93.4
#>       Current range (km2)  226.4
#>     Projected range (km2)    438
#>                Lost (km2)      0
#>              Gained (km2)  211.6
#>              Stable (km2)  226.4
#>  Range change (% of area)   93.5
#> Area with novel conditions (MESS < 0): 100%
```

``` r

terra::plot(projection$range_change, main = "Range change")
```

![](sdmApp_files/figure-html/range-change-1.png)

Every fit, ensemble and projection also maps its uncertainty: the
standard deviation across the cross-validation fold models of a fit, or
across the members of an ensemble, with the share of members predicting
presence (`agreement`). Here, where the two models disagree about the
projected suitability:

``` r

terra::plot(projection$uncertainty, main = "Uncertainty (SD across models)")
```

![](sdmApp_files/figure-html/uncertainty-1.png)

In the interface, the R-Code tab writes such a script for every step you
run, with the same settings and seeds, so that the script reproduces the
results of the interface.

### Exploring spatial cross-validation folds

Random splits of spatially structured data give over-optimistic error
estimates (Telford and Birks, 2009; Roberts et al., 2017). `sdmApp`
relies on `blockCV` to build spatially separated folds, and
[`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
draws the training and testing points of a chosen fold on top of a
background raster.

``` r

cv <- blockCV::cv_spatial(
  x = pa_data["Faidherbia.albida"],
  column = "Faidherbia.albida",
  r = r,
  size = 2000,          # block size in metres
  k = 5,
  selection = "random",
  iteration = 100,
  plot = FALSE,
  progress = FALSE,
  report = FALSE
)

sdmApp_fold_Explorer(cv, r, pa_data["Faidherbia.albida"], num = 1)
```

![](sdmApp_files/figure-html/fold-explorer-1.png)

[`sdmApp_fold_Explorer()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fold_Explorer.md)
accepts the objects returned by `cv_spatial()` and the other `cv_*()`
functions of `blockCV` 3.0 and later, as well as the legacy
`SpatialBlock` objects returned by `spatialBlock()` in older `blockCV`
versions. The blocks of the selected fold are outlined in red.

## A typical session in the GUI

The navigation bar exposes five tabs, which are meant to be visited in
order.

1.  **Help/About** gives a short description of the application and of
    the modelling options.
2.  **Data Upload** takes the raster predictors and the species
    occurrence file. Occurrence data can be supplied as CSV, Excel,
    Stata, SPSS or SAS. Nothing else in the interface is populated until
    this step succeeds.
3.  **Spatial Analysis** covers predictor screening. You can inspect the
    correlation matrix between predictors, run an ecological niche
    factor analysis
    ([`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md))
    to rank predictors by their contribution to marginality and
    specialisation, estimate the range of spatial autocorrelation, and
    build spatial blocks for cross-validation.
4.  **Modeling** fits the models. Bioclim, Domain, Mahalanobis, GLM,
    MaxEnt (with Java, or without through `maxnet`, Phillips et
    al. 2017), boosted regression trees (Elith et al., 2008), random
    forest and support vector machines are available, with or without a
    spatial blocking strategy, and results can be exported as rasters
    and tables.
5.  **R-Code** returns the R code corresponding to the session, so the
    analysis can be rerun, version controlled and shared.

A reasonable workflow is therefore: upload, drop strongly correlated
predictors, select predictors with the ENFA, choose a block size
informed by the spatial autocorrelation range, generate folds, fit one
or more models, compare them, then export both the maps and the R code.

## Session information

``` r

sessionInfo()
#> R version 4.6.2 (2026-10-29)
#> Platform: x86_64-pc-linux-gnu
#> Running under: Ubuntu 26.04.1 LTS
#> 
#> Matrix products: default
#> BLAS:   /usr/lib/x86_64-linux-gnu/openblas-pthread/libblas.so.3 
#> LAPACK: /usr/lib/x86_64-linux-gnu/openblas-pthread/libopenblasp-r0.3.32.so;  LAPACK version 3.12.0
#> 
#> locale:
#>  [1] LC_CTYPE=C.UTF-8       LC_NUMERIC=C           LC_TIME=C.UTF-8       
#>  [4] LC_COLLATE=C.UTF-8     LC_MONETARY=C.UTF-8    LC_MESSAGES=C.UTF-8   
#>  [7] LC_PAPER=C.UTF-8       LC_NAME=C              LC_ADDRESS=C          
#> [10] LC_TELEPHONE=C         LC_MEASUREMENT=C.UTF-8 LC_IDENTIFICATION=C   
#> 
#> time zone: UTC
#> tzcode source: system (glibc)
#> 
#> attached base packages:
#> [1] stats     graphics  grDevices utils     datasets  methods   base     
#> 
#> other attached packages:
#> [1] sdmApp_0.2.0
#> 
#> loaded via a namespace (and not attached):
#>  [1] s2_1.1.13            sass_0.5.0           class_7.3-24        
#>  [4] KernSmooth_2.23-27   lattice_0.23-1       digest_0.6.39       
#>  [7] magrittr_2.0.5       evaluate_1.0.5       grid_4.6.2          
#> [10] RColorBrewer_1.1-3   fastmap_1.2.0        jsonlite_2.1.0      
#> [13] e1071_1.7-17         DBI_1.4.0            promises_1.5.0      
#> [16] scales_1.4.0         blockCV_4.0-1        codetools_0.2-20    
#> [19] textshaping_1.1.0    jquerylib_0.1.4      cli_3.6.6           
#> [22] shiny_1.16.1         rlang_1.3.0          units_1.1-2         
#> [25] cowplot_1.2.0        withr_3.0.3          cachem_1.1.0        
#> [28] yaml_2.3.12          otel_0.3.0           parallel_4.6.2      
#> [31] raster_3.6-32        tools_4.6.2          ggplot2_4.0.5       
#> [34] httpuv_1.6.17        vctrs_0.7.4          R6_2.6.1            
#> [37] mime_0.13            proxy_0.4-29         lifecycle_1.0.5     
#> [40] classInt_0.4-11      randomForest_4.7-1.2 fs_2.1.0            
#> [43] htmlwidgets_1.6.4    ragg_1.6.0           desc_1.4.3          
#> [46] pillar_1.11.1        terra_1.9-67         pkgdown_2.2.1       
#> [49] bslib_0.12.0         later_1.4.8          gtable_0.3.6        
#> [52] dismo_1.3-16         glue_1.8.1           Rcpp_1.1.2          
#> [55] sf_1.1-4             systemfonts_1.3.6    xfun_0.64           
#> [58] knitr_1.53           xtable_1.8-8         farver_2.1.2        
#> [61] htmltools_0.5.9      labeling_0.4.3       rmarkdown_2.33      
#> [64] wk_0.9.5             compiler_4.6.2       S7_1.0.1            
#> [67] sp_2.2-4
```

## References

Aiello-Lammens, M.E., Boria, R.A., Radosavljevic, A., Vilela, B.,
Anderson, R.P. (2015). spThin: an R package for spatial thinning of
species occurrence records for use in ecological niche models.
*Ecography*, 38(5), 541-545.
[doi:10.1111/ecog.01132](https://doi.org/10.1111/ecog.01132)

Allouche, O., Tsoar, A., Kadmon, R. (2006). Assessing the accuracy of
species distribution models: prevalence, kappa and the true skill
statistic (TSS). *Journal of Applied Ecology*, 43(6), 1223-1232.
[doi:10.1111/j.1365-2664.2006.01214.x](https://doi.org/10.1111/j.1365-2664.2006.01214.x)

Bahn, V., McGill, B.J. (2012). Testing the predictive performance of
distribution models. *Oikos*, 122(3), 321-331.

Basille, M., Calenge, C., Marboutin, E., Andersen, R., Gaillard, J.-M.
(2008). Assessing habitat selection using multivariate statistics: some
refinements of the ecological-niche factor analysis. *Ecological
Modelling*, 211(1), 233-240.
[doi:10.1016/j.ecolmodel.2007.09.006](https://doi.org/10.1016/j.ecolmodel.2007.09.006)

Dormann, C.F., Elith, J., Bacher, S., et al. (2013). Collinearity: a
review of methods to deal with it and a simulation study evaluating
their performance. *Ecography*, 36(1), 27-46.
[doi:10.1111/j.1600-0587.2012.07348.x](https://doi.org/10.1111/j.1600-0587.2012.07348.x)

Eklundh, L., Jonsson, P. (2011). *TIMESAT 3.0 Software Manual*. Lund
University, Sweden.

Elith, J., Leathwick, J.R., Hastie, T. (2008). A working guide to
boosted regression trees. *Journal of Animal Ecology*, 77(4), 802-813.
[doi:10.1111/j.1365-2656.2008.01390.x](https://doi.org/10.1111/j.1365-2656.2008.01390.x)

Elith, J., Kearney, M., Phillips, S. (2010). The art of modelling
range-shifting species. *Methods in Ecology and Evolution*, 1(4),
330-342.
[doi:10.1111/j.2041-210X.2010.00036.x](https://doi.org/10.1111/j.2041-210X.2010.00036.x)

FAO (2020). *WaPOR database methodology*. Food and Agriculture
Organization of the United Nations, Rome.

Fick, S.E., Hijmans, R.J. (2017). WorldClim 2: new 1 km spatial
resolution climate surfaces for global land areas. *International
Journal of Climatology*, 37(12), 4302-4315.

Hastie, T., Tibshirani, R., Friedman, J. (2009). *The Elements of
Statistical Learning: Data Mining, Inference, and Prediction*, 2nd
edition. Springer, New York.

Hengl, T., Heuvelink, G.B.M., Kempen, B., et al. (2015). Mapping soil
properties of Africa at 250 m resolution: random forests significantly
improve current predictions. *PLoS ONE*, 10(6), e0125814.

Hiemstra, P.H., Pebesma, E.J., Twenhofel, C.J., Heuvelink, G.B. (2009).
Real-time automatic interpolation of ambient gamma dose rates from the
Dutch radioactivity monitoring network. *Computers and Geosciences*,
35(8), 1711-1721.

Hirzel, A.H., Hausser, J., Chessel, D., Perrin, N. (2002).
Ecological-niche factor analysis: how to compute habitat-suitability
maps without absence data? *Ecology*, 83(7), 2027-2036.

Hirzel, A.H., Le Lay, G., Helfer, V., Randin, C., Guisan, A. (2006).
Evaluating the ability of habitat suitability models to predict species
presences. *Ecological Modelling*, 199(2), 142-152.
[doi:10.1016/j.ecolmodel.2006.05.017](https://doi.org/10.1016/j.ecolmodel.2006.05.017)

Ndao, B., Leroux, L., Diouf, A.A., Soti, V., Sambou, B. (2019). A remote
sensing based approach for optimizing sampling strategies in crop
monitoring and crop yield estimation studies. In: Wade, S. (Ed.), *Earth
Observations and Geospatial Science in Service of Sustainable
Development Goals*. Springer, pp. 25-36.
[doi:10.1007/978-3-030-16016-6_3](https://doi.org/10.1007/978-3-030-16016-6_3)

O’Sullivan, D., Unwin, D.J. (2010). *Geographic Information Analysis*,
2nd edition. John Wiley and Sons.

Phillips, S.J., Anderson, R.P., Dudik, M., Schapire, R.E., Blair, M.E.
(2017). Opening the black box: an open-source release of Maxent.
*Ecography*, 40(7), 887-893.

Rinnan, D.S., Lawler, J. (2019). Climate-niche factor analysis: a
spatial approach to quantifying species vulnerability to climate change.
*Ecography*, 42, 1494-1503.
[doi:10.1111/ecog.03937](https://doi.org/10.1111/ecog.03937)

Roberts, D.R., Bahn, V., Ciuti, S., et al. (2017). Cross-validation
strategies for data with temporal, spatial, hierarchical, or
phylogenetic structure. *Ecography*, 40(8), 913-929.

Telford, R.J., Birks, H.J.B. (2009). Evaluation of transfer functions in
spatially structured environments. *Quaternary Science Reviews*, 28(13),
1309-1316.

Thuiller, W., Lafourcade, B., Engler, R., Araujo, M.B. (2009). BIOMOD: a
platform for ensemble forecasting of species distributions. *Ecography*,
32(3), 369-373.
[doi:10.1111/j.1600-0587.2008.05742.x](https://doi.org/10.1111/j.1600-0587.2008.05742.x)

Valavi, R., Elith, J., Lahoz-Monfort, J.J., Guillera-Arroita, G. (2019).
blockCV: An R package for generating spatially or environmentally
separated folds for k-fold cross-validation of species distribution
models. *Methods in Ecology and Evolution*, 10, 225-232.
[doi:10.1111/2041-210X.13107](https://doi.org/10.1111/2041-210X.13107)

Winchell, M., Srinivasan, R., Di Luzio, M., Arnold, J. (2010). *ArcSWAT
Interface for SWAT2009: User’s Guide*. Texas Agricultural Experiment
Station, Texas.
