# Download current WorldClim bioclimatic variables

The 19 bioclimatic variables of WorldClim 2.1 (Fick and Hijmans 2017),
cropped to a longitude/latitude bounding box and named `bio1` ...
`bio19`. Needs geodata and an internet connection; downloads are cached.

## Usage

``` r
sdmApp_worldclim(extent, res = 10, path = worldclim_cache())
```

## Arguments

- extent:

  Bounding box `c(xmin, xmax, ymin, ymax)` in degrees.

- res:

  Resolution in minutes of a degree: 10, 5, 2.5 or 0.5.

- path:

  Folder where the downloads are kept.

## Value

A `SpatRaster`.

## References

Fick, S. E. and Hijmans, R. J. (2017). WorldClim 2: new 1-km spatial
resolution climate surfaces for global land areas. *International
Journal of Climatology*, 37, 4302–4315.
[doi:10.1002/joc.5086](https://doi.org/10.1002/joc.5086)
