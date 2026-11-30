# Plot an ecological-niche factor analysis

Biplot of an ENFA: the global habitat (white) and the species habitat
(grey) on two factors, drawn as convex hulls, with the coefficients of
the predictors as arrows.

## Usage

``` r
sdmApp_enfa_plot(x, xax = 1, yax = 2, p = 0.99, n = 5)
```

## Arguments

- x:

  An object returned by
  [`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md).

- xax, yax:

  Integer. Factors on the horizontal and vertical axes; 1 is the
  marginality factor, 2 the first specialization factor, and so on.

- p:

  Proportion of cells kept when drawing the hulls: the most outlying
  `1 - p` cells are left out so that a few extreme cells do not dominate
  the picture. Use `1` to keep them all.

- n:

  Number of predictors, the ones with the longest arrows, to label.

## Value

A [ggplot2::ggplot](https://ggplot2.tidyverse.org/reference/ggplot.html)
object.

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
sdmApp_enfa_plot(sdmApp_enfa(env, presence), yax = 3)
```
