# Multivariate environmental similarity surface (MESS)

Measures how similar the environment of each cell is to the conditions
used to fit a model (Elith et al. 2010). Negative values flag cells
where at least one predictor is outside the range of the reference data,
so that predictions there are extrapolations and should be interpreted
with care. This is essential when projecting a model to future climates
or to a new region.

## Usage

``` r
sdmApp_mess(env, reference, full = FALSE)
```

## Arguments

- env:

  A
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  (or
  [raster::Raster](https://rdrr.io/pkg/raster/man/Raster-classes.html))
  of predictors where similarity is assessed (for example future
  climate).

- reference:

  A data frame or matrix of reference predictor values (for example the
  values at the occurrence points used to fit the model), with column
  names matching the layer names of `env`.

- full:

  Logical. If `TRUE`, also return the similarity of each predictor, as
  extra layers.

## Value

A
[terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
with a `mess` layer (and one layer per predictor if `full = TRUE`).

## Details

For each predictor, the similarity of a cell with value \\p\\ is
computed from \\f\\, the percentage of reference values not larger than
\\p\\: \\100 (p - min) / (max - min)\\ if \\f = 0\\, \\2f\\ if \\0 \< f
\le 50\\, \\2 (100 - f)\\ if \\50 \le f \< 100\\ and \\100 (max - p) /
(max - min)\\ if \\f = 100\\. The MESS is the minimum similarity across
predictors. The result is the same as
[`dismo::mess()`](https://rdrr.io/pkg/dismo/man/mess.html), except that
cells where a predictor is missing are `NA` (dismo then uses the
remaining predictors).

For a categorical predictor (a factor in `env` or in `reference`), the
similarity is 100 for the categories found in the reference data and
-100 for the others, which are novel conditions.

## References

Elith, J., Kearney, M. and Phillips, S. (2010). The art of modelling
range-shifting species. *Methods in Ecology and Evolution*, 1(4),
330–342.
[doi:10.1111/j.2041-210X.2010.00036.x](https://doi.org/10.1111/j.2041-210X.2010.00036.x)

## Examples

``` r
env <- terra::rast(system.file("extdata", c("bio1.tif", "bio12.tif"),
  package = "sdmApp"
))
# Reference conditions: a subset of the cells.
set.seed(1)
reference <- terra::spatSample(env, 200, na.rm = TRUE, as.df = TRUE)
m <- sdmApp_mess(env, reference)
terra::plot(m)
```
