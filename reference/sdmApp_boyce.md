# Continuous Boyce index

Evaluates a habitat suitability model with presence data only (Boyce et
al. 2002; Hirzel et al. 2006). A window moves along the range of
predicted suitability; in each position the ratio of the share of
presences to the share of the study area (the predicted-to-expected,
P/E, ratio) is computed. The index is the Spearman correlation between
the P/E ratio and suitability: close to 1 for a model whose suitability
increases with the actual frequency of presences, around 0 for a random
model, and negative for a counter-predictive one. The computation
follows `ecospat::ecospat.boyce()` (Di Cola et al. 2017) with its
default settings.

## Usage

``` r
sdmApp_boyce(suitability, presence, window = NULL, resolution = 100)
```

## Arguments

- suitability:

  Predicted suitability over the study area: a numeric vector (for
  example a sample of raster cells) or a single-layer
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html).

- presence:

  Predicted suitability at the presence points: a numeric vector. When
  `suitability` is a SpatRaster, a two-column matrix or data frame of
  presence coordinates is also accepted.

- window:

  Width of the moving window. By default a tenth of the range of
  `suitability`.

- resolution:

  Number of window positions.

## Value

A list with `boyce` (the index), and `suitability` and `pe_ratio`, the
window centres and their P/E ratios (to plot the P/E curve).

## References

Boyce, M. S., Vernier, P. R., Nielsen, S. E. and Schmiegelow, F. K. A.
(2002). Evaluating resource selection functions. *Ecological Modelling*,
157(2–3), 281–300.
[doi:10.1016/S0304-3800(02)00200-4](https://doi.org/10.1016/S0304-3800%2802%2900200-4)

Hirzel, A. H., Le Lay, G., Helfer, V., Randin, C. and Guisan, A. (2006).
Evaluating the ability of habitat suitability models to predict species
presences. *Ecological Modelling*, 199(2), 142–152.
[doi:10.1016/j.ecolmodel.2006.05.017](https://doi.org/10.1016/j.ecolmodel.2006.05.017)

Di Cola, V. et al. (2017). ecospat: an R package to support spatial
analyses and modeling of species niches and distributions. *Ecography*,
40(6), 774–787.
[doi:10.1111/ecog.02671](https://doi.org/10.1111/ecog.02671)

## See also

[`sdmApp_tss()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_tss.md).

## Examples

``` r
set.seed(1)
area <- runif(5000)
# Presences more frequent where suitability is high: index close to 1.
presence <- sample(area, 200, prob = area^2)
sdmApp_boyce(area, presence)$boyce
#> [1] 0.9843042
# Presences at random: index close to 0.
sdmApp_boyce(area, sample(area, 200))$boyce
#> [1] 0.4331679
```
