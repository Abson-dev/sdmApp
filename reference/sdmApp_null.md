# Null-model significance of a model

Tests whether a model predicts better than chance. The presence/absence
labels of the fitting points are shuffled, which breaks the link between
the species and the environment while keeping the points, their spatial
and environmental structure, the method, its settings and the
cross-validation folds. The model is cross-validated `n` times on
shuffled labels, giving null distributions of the mean AUC, TSS and
Boyce index, against which the observed values are compared (Raes and
ter Steege 2007; Bohl et al. 2019). With few presences or clustered
data, models can score well by chance: this tells whether the observed
score is unusual.

## Usage

``` r
sdmApp_null(x, n = 99, seed = 1994, cores = 1)
```

## Arguments

- x:

  An `sdmApp_fit` object.

- n:

  Number of null models (shuffles).

- seed:

  Seed of the shuffles.

- cores:

  Number of CPU cores: the null models are fitted in parallel when
  greater than 1, with the same results.

## Value

An object of class `sdmApp_null`: a list with the `method`, the `null`
metrics (one row per null model), and a `summary` table giving, for each
metric, the `observed` value, the mean and standard deviation of the
null values, the `z` score ((observed - null mean) / null standard
deviation) and the one-sided `p_value`, the share of null models scoring
at least as well, counting the observed model ((1 + number of null
values \>= observed) / (n + 1)).

## References

Bohl, C. L., Kass, J. M. and Anderson, R. P. (2019). A new null model
approach to quantify performance and significance for ecological niche
models of species distributions. *Journal of Biogeography*, 46,
1101–1111. [doi:10.1111/jbi.13573](https://doi.org/10.1111/jbi.13573)

Raes, N. and ter Steege, H. (2007). A null-model for significance
testing of presence-only species distribution models. *Ecography*, 30,
727–736.
[doi:10.1111/j.2007.0906-7590.05041.x](https://doi.org/10.1111/j.2007.0906-7590.05041.x)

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
  sdmApp_null(fit, n = 19)
}
#> sdmApp null models: Generalized Linear Models - 19 models fitted on shuffled presence/absence labels
#> 
#>       metric observed null_mean null_sd      z p_value  n
#>          AUC   0.4424    0.4929   0.035 -1.444    0.90 19
#>    TSS (max)   0.0584    0.0758   0.036 -0.484    0.65 19
#>  Boyce index  -0.3470   -0.0634   0.460 -0.617    0.80 19
#> 
#> p_value: share of null models scoring at least as well.
# }
```
