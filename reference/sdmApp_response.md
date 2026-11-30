# Response curves

Marginal response curves: each numeric predictor varies over its
observed range while the others are held at their median (first value
for factors).

## Usage

``` r
sdmApp_response(x, n = 100)
```

## Arguments

- x:

  An `sdmApp_fit` or `sdmApp_ensemble` object.

- n:

  Number of points of each curve.

## Value

A data frame with the `variable`, its `value` and the `prediction`.
