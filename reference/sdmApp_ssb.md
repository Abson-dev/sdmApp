# Spatial sorting bias of cross-validation folds

Measures, for each cross-validation fold of a model, whether the test
presences lie closer to the training presences than the test absences do
(Hijmans 2012). When they do, a model can score a high AUC merely by
telling places near known presences from places far from them, without
learning anything about the environment: the AUC is then inflated.

## Usage

``` r
sdmApp_ssb(x)
```

## Arguments

- x:

  An `sdmApp_fit` object.

## Value

A data frame with one row per fold: the mean distance (in metres for
geographic coordinates, map units otherwise) from the test presences
(`presence_distance`) and test absences (`absence_distance`) to the
nearest training presence, and their ratio `ssb`.

## Details

For each fold, the distance from every test presence to the nearest
training presence, and from every test absence to the nearest training
presence, are computed (great-circle distances for geographic
coordinates). The spatial sorting bias is the ratio of their means:
close to 1, the evaluation is not biased by distance; well below 1 (for
example under 0.5), test presences are much closer to training data than
test absences, which is typical of random folds with clustered
presences. Spatial blocks or environmental folds reduce the bias.

## References

Hijmans, R. J. (2012). Cross-validation of species distribution models:
removing spatial sorting bias and calibration with a null model.
*Ecology*, 93, 679–688.
[doi:10.1890/11-0826.1](https://doi.org/10.1890/11-0826.1)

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
  sdmApp_ssb(fit)
}
#>   fold presence_distance absence_distance       ssb
#> 1    1          73.94883        173.60441 0.4259617
#> 2    2          42.26419         56.83304 0.7436553
#> 3    3          31.88676         49.96939 0.6381258
# }
```
