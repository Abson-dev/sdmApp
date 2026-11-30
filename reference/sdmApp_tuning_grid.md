# Default grid of settings to tune

The settings compared by
[`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md)
when no grid is given, chosen to span the usual range of each method
(see the Settings section of
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)).

## Usage

``` r
sdmApp_tuning_grid(method, n_predictors = 3)
```

## Arguments

- method:

  A modelling method with settings (all but the profile methods
  `"bioclim"`, `"domain"` and `"mahal"`).

- n_predictors:

  Number of predictors, which bounds `mtry` for random forests.

## Value

A data frame with one row per combination of settings.

## Examples

``` r
sdmApp_tuning_grid("maxnet")
#>    regmult classes
#> 1      0.5       l
#> 2      1.0       l
#> 3      2.0       l
#> 4      4.0       l
#> 5      0.5      lq
#> 6      1.0      lq
#> 7      2.0      lq
#> 8      4.0      lq
#> 9      0.5     lqh
#> 10     1.0     lqh
#> 11     2.0     lqh
#> 12     4.0     lqh
sdmApp_tuning_grid("rf", n_predictors = 4)
#>   mtry nodesize
#> 1    1        5
#> 2    2        5
#> 3    3        5
#> 4    4        5
#> 5    1       20
#> 6    2       20
#> 7    3       20
#> 8    4       20
```
