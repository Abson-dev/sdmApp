# Occurrence table as presence/absence points

Turns a table of occurrences into an `sf` point layer holding a single
numeric presence (1) / absence (0) column named after `species`. Rows
with missing coordinates or species values are dropped.

## Usage

``` r
sdmApp_occurrences(df, lon, lat, species, crs)
```

## Arguments

- df:

  A data frame.

- lon, lat:

  Names of the coordinate columns.

- species:

  Name of the 0/1 species column.

- crs:

  Coordinate reference system of the coordinates, for example
  `terra::crs(env)`.

## Value

An `sf` object.

## Examples

``` r
occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
  package = "sdmApp"
))
sdmApp_occurrences(occ, "X_WGS84", "Y_WGS84", "Faidherbia.albida",
  crs = "EPSG:4326"
)
#> Simple feature collection with 9258 features and 1 field
#> Geometry type: POINT
#> Dimension:     XY
#> Bounding box:  xmin: -16.53864 ymin: 14.45461 xmax: -16.35454 ymax: 14.63543
#> Geodetic CRS:  WGS 84
#> First 10 features:
#>    Faidherbia.albida                   geometry
#> 1                  1  POINT (-16.36169 14.6336)
#> 2                  1 POINT (-16.36178 14.63363)
#> 3                  1 POINT (-16.36167 14.63375)
#> 4                  1 POINT (-16.36139 14.63381)
#> 5                  1 POINT (-16.36135 14.63413)
#> 6                  1 POINT (-16.36125 14.63397)
#> 7                  1 POINT (-16.36112 14.63396)
#> 8                  0 POINT (-16.36122 14.63301)
#> 9                  0 POINT (-16.36109 14.63304)
#> 10                 0 POINT (-16.36073 14.63355)
```
