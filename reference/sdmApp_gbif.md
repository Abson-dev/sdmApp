# Download occurrences from GBIF

Georeferenced occurrences of a species from GBIF, within a
longitude/latitude bounding box, without records flagged with geospatial
issues or at (0, 0). Needs rgbif and an internet connection.

## Usage

``` r
sdmApp_gbif(species, extent, limit = 2000)
```

## Arguments

- species:

  Scientific name.

- extent:

  Bounding box `c(xmin, xmax, ymin, ymax)` in degrees.

- limit:

  Maximum number of records.

## Value

A data frame of unique `lon`, `lat` coordinates.
