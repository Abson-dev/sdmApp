# Ecological-niche factor analysis (ENFA)

Compares the environmental conditions where a species occurs with those
available in the whole study area, and summarises the difference along
one axis of *marginality* and several axes of *specialization* (Hirzel
et al. 2002). The computation follows the factorial formulation of
Basille et al. (2008), as implemented in the CENFA package (Rinnan and
Lawler 2019), and returns the same results on the same data.

## Usage

``` r
sdmApp_enfa(env, presence)
```

## Arguments

- env:

  A
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  (or
  [raster::Raster](https://rdrr.io/pkg/raster/man/Raster-classes.html))
  object with the environmental predictors, at least two layers.

- presence:

  Species presence locations: an `sf` point object, a
  [terra::SpatVector](https://rspatial.github.io/terra/reference/SpatVector-class.html),
  a `Spatial*` object, or a two-column matrix or data frame of x/y
  coordinates in the coordinate reference system of `env`.

## Value

An object of class `sdmApp_enfa`: a list with

- `marginality`:

  Overall marginality: the norm of the marginality vector. Values above
  1 indicate a habitat clearly different from the average conditions.

- `specialization`:

  Overall specialization: the square root of the mean of the eigenvalues
  in `sf`. Values above 1 indicate a species restricted to a narrow
  range of conditions.

- `marginality_vector`:

  Named vector: the species mean of each standardised predictor.

- `sf`:

  Eigenvalues of the marginality (first) and specialization factors.

- `sf_prop`:

  `sf` as proportions of their sum.

- `co`:

  Matrix of coefficients: one row per predictor and one column per
  factor (`Marg`, `Spec1`, `Spec2`, ...).

- `n_significant`:

  Number of significant factors, marginality included, according to the
  broken-stick rule applied to `sf` (see
  [`sdmApp_broken_stick()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_broken_stick.md)),
  as in CENFA.

- `species_cov`, `global_cov`:

  Covariance matrices \\R_S\\ and \\R_G\\ of the standardised
  predictors.

- `species_scores`, `global_scores`:

  Coordinates of the species and global cells on the factors, used by
  [`sdmApp_enfa_plot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa_plot.md).

- `n_presence_cells`:

  Number of cells forming the species habitat.

## Details

The environmental layers are standardised with the mean and standard
deviation of the whole raster (the *global*, or available, habitat), and
their covariance matrix \\R_G\\ is computed. The *species* habitat is
made of the raster cells holding at least one presence. Its mean in the
standardised space is the marginality vector \\m\\, and its covariance
matrix is \\R_S\\. The specialization factors are the eigenvectors of
\\W = R_S^{-1/2} R_G R_S^{-1/2}\\ after projection orthogonally to the
marginality, and the eigenvalues measure how much narrower the species
habitat is than the global habitat along each factor.

## References

Hirzel, A. H., Hausser, J., Chessel, D. and Perrin, N. (2002).
Ecological-niche factor analysis: how to compute habitat-suitability
maps without absence data? *Ecology*, 83(7), 2027–2036.

Basille, M., Calenge, C., Marboutin, E., Andersen, R. and Gaillard,
J.-M. (2008). Assessing habitat selection using multivariate statistics:
some refinements of the ecological-niche factor analysis. *Ecological
Modelling*, 211(1), 233–240.
[doi:10.1016/j.ecolmodel.2007.09.006](https://doi.org/10.1016/j.ecolmodel.2007.09.006)

Rinnan, D. S. and Lawler, J. (2019). Climate-niche factor analysis: a
spatial approach to quantifying species vulnerability to climate change.
*Ecography*, 42(8), 1494–1503.
[doi:10.1111/ecog.03937](https://doi.org/10.1111/ecog.03937)

## See also

[`sdmApp_enfa_plot()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa_plot.md)
for the biplot,
[`sdmApp_broken_stick()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_broken_stick.md).

## Author

Aboubacar HEMA

## Examples

``` r
env <- terra::rast(system.file("extdata", c(
  "bio1.tif", "bio12.tif",
  "Elev.tif"
), package = "sdmApp"))
occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
  package = "sdmApp"
))
presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]

enfa <- sdmApp_enfa(env, presence)
enfa
#> Ecological-niche factor analysis
#> 
#> Presence cells:    722 
#> Marginality:       0.162 
#> Specialization:    1.06 
#> Significant factors (broken stick): 2 
#> 
#> Coefficients:
#>        Marg Spec1  Spec2
#> bio1  -0.04 0.333 -0.455
#> bio12  0.12 0.667  0.475
#> Elev  -0.10 0.666  0.753
sdmApp_enfa_plot(enfa)
```
