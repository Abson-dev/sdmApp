# Permutation importance of the predictors

One minus the correlation between a model's predictions on its fitting
data and its predictions once a predictor's values are shuffled,
averaged over `n_rep` shuffles, as in biomod2 (Thuiller et al. 2009). 0
means the model ignores the predictor; values near 1 mean it drives the
predictions. It is computed the same way for every method and for
ensembles, so models can be compared.

## Usage

``` r
sdmApp_importance(x, n_rep = 5, seed = 1994)
```

## Arguments

- x:

  An `sdmApp_fit` or `sdmApp_ensemble` object.

- n_rep:

  Number of shuffles per predictor.

- seed:

  Seed of the shuffles.

## Value

A data frame with the `variable`, its `importance` and its `percent`
share of the total.

## References

Thuiller, W., Lafourcade, B., Engler, R. and Araujo, M. B. (2009).
BIOMOD: a platform for ensemble forecasting of species distributions.
*Ecography*, 32, 369–373.
[doi:10.1111/j.1600-0587.2008.05742.x](https://doi.org/10.1111/j.1600-0587.2008.05742.x)
