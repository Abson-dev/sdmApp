# Read environmental layers

Reads raster files into a single `SpatRaster`, one layer per file named
after the file (made a valid R name: `"land use.tif"` gives `land.use`).
Only the first band of a file is read. Layers that do not share the
geometry of the first one are projected or resampled onto it (nearest
neighbour for categorical layers, bilinear otherwise).

## Usage

``` r
sdmApp_read_layers(paths, categorical = character())
```

## Arguments

- paths:

  Paths of raster files (any format read by terra).

- categorical:

  Names (file names without extension) of the categorical layers,
  converted to factors. Give them for projection layers too, so that
  their codes are not averaged when resampled.

## Value

A `SpatRaster`.

## Examples

``` r
env <- sdmApp_read_layers(system.file("extdata",
  c("bio1.tif", "bio12.tif"),
  package = "sdmApp"
))
names(env)
#> [1] "bio1"  "bio12"
```
