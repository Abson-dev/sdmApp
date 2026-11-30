# Modelling methods available in sdmApp

Modelling methods available in sdmApp

## Usage

``` r
sdmApp_methods()
```

## Value

A data frame with one row per method: its `id` (to pass to
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)),
`label`, `group` and the `package` it needs.

## Examples

``` r
sdmApp_methods()
#>        id                     label                       group      package
#> 1 bioclim                   Bioclim              Profile models        dismo
#> 2  domain                    Domain              Profile models        dismo
#> 3   mahal      Mahalanobis distance              Profile models        dismo
#> 4     glm Generalized Linear Models Classical regression models        stats
#> 5  maxent             MaxEnt (Java)     Machine learning models        rJava
#> 6  maxnet           MaxEnt (maxnet)     Machine learning models       maxnet
#> 7     brt  Boosted Regression Trees     Machine learning models          gbm
#> 8      rf             Random Forest     Machine learning models randomForest
#> 9     svm   Support Vector Machines     Machine learning models      kernlab
```
