# Response curves

How the predicted suitability changes along each numeric predictor.

## Usage

``` r
sdmApp_response(
  x,
  n = 100,
  type = c("marginal", "partial"),
  sample = 500,
  seed = 1994
)
```

## Arguments

- x:

  An `sdmApp_fit` or `sdmApp_ensemble` object.

- n:

  Number of points of each curve.

- type:

  `"marginal"` or `"partial"`.

- sample:

  Number of fitting points averaged over by partial dependence curves
  (all of them when fewer).

- seed:

  Seed of the sample of points.

## Value

A data frame with the `variable`, its `value` and the `prediction`.

## Details

Two kinds of curves are available. *Marginal* curves (the default) vary
one predictor over its observed range while the others are held at their
median (first value for factors). *Partial dependence* curves (Friedman
2001) set the predictor to each value in turn for a sample of the
fitting points, keeping their observed values of the other predictors,
and average the predictions. They reflect combinations of conditions
that actually occur, which matters when predictors are correlated or
interact (random forests, boosted trees), while the median combination
of marginal curves may not exist.

## References

Friedman, J. H. (2001). Greedy function approximation: a gradient
boosting machine. *The Annals of Statistics*, 29, 1189–1232.
[doi:10.1214/aos/1013203451](https://doi.org/10.1214/aos/1013203451)
