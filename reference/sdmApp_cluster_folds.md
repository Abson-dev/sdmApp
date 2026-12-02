# Environmental cross-validation folds

Groups occurrence points into `k` folds by k-means clustering of their
predictor values, with
[`blockCV::cv_cluster()`](https://rdrr.io/pkg/blockCV/man/cv_cluster.html),
so that each test fold holds environmental conditions the model was not
fitted on, as when projecting to a future climate (Roberts et al. 2017).

## Usage

``` r
sdmApp_cluster_folds(occ, env, column, k = 5, seed = 1994)
```

## Arguments

- occ:

  An `sf` object of presence (1) and absence or background (0) points,
  for example from
  [`sdmApp_occurrences()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_occurrences.md).

- env:

  A `SpatRaster` of the predictors.

- column:

  Name of the 0/1 column of `occ`.

- k:

  Number of folds.

- seed:

  Seed of the clustering.

## Value

A `cv_cluster` object of blockCV whose `folds_ids` has one entry per row
of `occ` (`NA` for points without predictor values) and whose
`folds_list` refers to rows of `occ`, to pass to the `fold_ids` argument
of
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
or
[`sdmApp_tune()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tune.md).
Its `dropped` element gives the number of points without predictor
values.

## Details

Points falling on cells without values in every layer of `env` (for
example on coasts) cannot be clustered: they are left out of the
clustering and get no fold (`NA` in `folds_ids`), which
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
ignores, as it ignores such points anyway. The clustering is seeded with
[`set.seed()`](https://rdrr.io/r/base/Random.html), as
[`blockCV::cv_cluster()`](https://rdrr.io/pkg/blockCV/man/cv_cluster.html)
does not use its `seed` argument for point data.

## References

Roberts, D. R., Bahn, V., Ciuti, S., et al. (2017). Cross-validation
strategies for data with temporal, spatial, hierarchical, or
phylogenetic structure. *Ecography*, 40, 913–929.
[doi:10.1111/ecog.02881](https://doi.org/10.1111/ecog.02881)

## Examples

``` r
# \donttest{
if (requireNamespace("blockCV", quietly = TRUE)) {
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
  folds <- sdmApp_cluster_folds(occ, env, "Faidherbia.albida", k = 4)
  table(folds$folds_ids)
}
#> 
#>   1   2   3   4 
#> 119  69 227  85 
# }
```
