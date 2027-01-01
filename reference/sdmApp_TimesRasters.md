# Mask a probability-of-occurrence map with a presence/absence map

Multiplies a probability-of-occurrence raster by a presence/absence
raster so that only cells predicted as presence keep their probability
value; absence cells become zero. The name of the first raster is
preserved on the result.

## Usage

``` r
sdmApp_TimesRasters(x, y)
```

## Arguments

- x:

  Probability-of-occurrence map, a
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  object.

- y:

  Presence/absence map, a
  [terra::SpatRaster](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  object with the same extent, resolution and coordinate reference
  system as `x`. Two
  [raster::RasterLayer](https://rdrr.io/pkg/raster/man/Raster-classes.html)
  objects are also accepted.

## Value

The probability of occurrence restricted to presence cells, an object of
the same class as `x`.

## Author

Aboubacar HEMA

## Examples

``` r
r <- terra::rast(system.file("extdata", "AETI.tif", package = "sdmApp"))
r2 <- r > terra::global(r, "mean", na.rm = TRUE)[[1]]
r <- r / terra::global(r, "max", na.rm = TRUE)[[1]]
names(r) <- "probability of occurrence"
z <- sdmApp_TimesRasters(r, r2)
sdmApp_RasterPlot(z)
```
