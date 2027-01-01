# Variance inflation factors of environmental predictors

Measures the collinearity among environmental predictors with the
variance inflation factor (VIF), and selects a subset of predictors by
removing, one at a time, the predictor with the highest VIF until all
are below `threshold` (the stepwise procedure of `usdm::vifstep()`,
Naimi et al. 2014). Collinear predictors make model coefficients
unstable and projections to new conditions unreliable (Dormann et al.
2013).

## Usage

``` r
sdmApp_vif(env, threshold = 10, size = 10000, seed = 1)
```

## Arguments

- env:

  A
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  (or
  [raster::Raster](https://rdrr.io/pkg/raster/man/Raster-classes.html))
  of predictors, or a data frame of predictor values.

- threshold:

  Predictors are removed while the largest VIF exceeds this value. 10 is
  a common choice; 5 is stricter.

- size:

  Number of raster cells sampled to compute the correlations.

- seed:

  Random seed for the cell sample.

## Value

A data frame with one row per continuous predictor: its VIF with all
predictors (`vif`), its VIF among the retained predictors
(`vif_selected`, `NA` for removed ones), whether it is kept, and the
step at which it was removed.

## Details

The VIF of predictor \\j\\ is \\1 / (1 - R_j^2)\\, where \\R_j^2\\ is
the coefficient of determination of the regression of \\j\\ on the other
predictors. Perfectly collinear predictors, and predictors that do not
vary, get an infinite VIF. Categorical predictors have no VIF and are
left out.

## References

Dormann, C. F. et al. (2013). Collinearity: a review of methods to deal
with it and a simulation study evaluating their performance.
*Ecography*, 36(1), 27–46.
[doi:10.1111/j.1600-0587.2012.07348.x](https://doi.org/10.1111/j.1600-0587.2012.07348.x)

Naimi, B., Hamm, N. A. S., Groen, T. A., Skidmore, A. K. and Toxopeus,
A. G. (2014). Where is positional uncertainty a problem for species
distribution modelling? *Ecography*, 37(2), 191–203.
[doi:10.1111/j.1600-0587.2013.00205.x](https://doi.org/10.1111/j.1600-0587.2013.00205.x)

## Examples

``` r
env <- terra::rast(system.file("extdata",
  c("bio1.tif", "bio5.tif", "bio6.tif", "bio12.tif", "Elev.tif"),
  package = "sdmApp"
))
sdmApp_vif(env)
#>   variable       vif vif_selected  keep removed_at_step
#> 1     bio1 15.832398           NA FALSE               1
#> 2     bio5 12.418249     1.277268  TRUE              NA
#> 3     bio6 14.271561     4.624736  TRUE              NA
#> 4    bio12  5.356767     5.285441  TRUE              NA
#> 5     Elev  2.791901     2.569828  TRUE              NA
```
