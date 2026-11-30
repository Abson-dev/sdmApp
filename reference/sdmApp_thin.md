# Spatial thinning of occurrence records

Removes presence records until no two of them are closer than `distance`
kilometres, to reduce the effect of uneven sampling effort (records
clustered around roads, towns or field stations).

## Usage

``` r
sdmApp_thin(x, distance, column = NULL, seed = 1994)
```

## Arguments

- x:

  An `sf` object of points.

- distance:

  Minimum distance between two kept records, in kilometres.

- column:

  Optional name of a 0/1 column of `x`. When given, only the rows where
  it equals 1 (the presences) are thinned; absences and background
  points are all kept.

- seed:

  Seed of the random number generator used to break ties, so the result
  is reproducible. `NULL` leaves the generator untouched.

## Value

`x` without the removed records, rows in their original order. The
attribute `"thinned"` gives the number of records removed.

## Details

The algorithm is the one of the spThin package (Aiello-Lammens et al.
2015): the record with the most neighbours closer than `distance` is
removed, ties being broken at random, until no record has such a
neighbour. This keeps more records than dropping them in a random order.
Distances are great-circle distances for geographic coordinates and
Euclidean distances otherwise.

Thinning is meant for presence-only records, used with background points
(for example GBIF occurrences). With presence/absence survey data,
thinning only the presences leaves the absences dense where presences
were removed, which biases models towards absence in well-surveyed
areas: thin both (no `column`) or neither.

## References

Aiello-Lammens, M. E., Boria, R. A., Radosavljevic, A., Vilela, B. and
Anderson, R. P. (2015). spThin: an R package for spatial thinning of
species occurrence records for use in ecological niche models.
*Ecography*, 38, 541–545.
[doi:10.1111/ecog.01132](https://doi.org/10.1111/ecog.01132)

## Examples

``` r
occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
  package = "sdmApp"
))
occ <- sf::st_as_sf(occ, coords = c("X_WGS84", "Y_WGS84"), crs = 4326)
thinned <- sdmApp_thin(occ, distance = 1, column = "Faidherbia.albida")
attr(thinned, "thinned")
#> [1] 3702
```
