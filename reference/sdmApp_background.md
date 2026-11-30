# Add background points to presences

Presence points plus background (pseudo-absence) points drawn from the
cells of `env` holding no presence.

## Usage

``` r
sdmApp_background(
  presence,
  env,
  n = 1000,
  species = "species",
  seed = 1,
  buffer = NULL,
  bias = NULL
)
```

## Arguments

- presence:

  A two-column matrix or data frame of presence coordinates, in the
  coordinate reference system of `env`.

- env:

  A `SpatRaster`; background points are drawn from its cells with
  values.

- n:

  Number of background points.

- species:

  Name of the species, used (made syntactic) for the 0/1 column.

- seed:

  Seed of the random sample.

- buffer:

  Optional distance in kilometres: background points are drawn only
  within this distance of a presence.

- bias:

  Optional `SpatRaster` of non-negative sampling weights (resampled to
  `env` if needed); cells are drawn with probability proportional to
  their weight, and cells with a missing or zero weight are never drawn.

## Value

A data frame with `x`, `y` and the 0/1 species column. A warning is
given when fewer than `n` cells are available.

## Details

By default the background is drawn at random over the whole area. Two
common refinements are available. `buffer` draws it only within a
distance of the presences, so that it reflects the area the species
could reach rather than conditions far away (VanDerWal et al. 2009).
`bias` draws it in proportion to a sampling-effort surface, for example
the density of records of related species (a target-group background),
so that presences and background share the same sampling bias, which
then cancels out (Phillips et al. 2009).

## References

Phillips, S. J., Dudik, M., Elith, J., Graham, C. H., Lehmann, A.,
Leathwick, J. and Ferrier, S. (2009). Sample selection bias and
presence-only distribution models: implications for background and
pseudo-absence data. *Ecological Applications*, 19, 181–197.
[doi:10.1890/07-2153.1](https://doi.org/10.1890/07-2153.1)

VanDerWal, J., Shoo, L. P., Graham, C. and Williams, S. E. (2009).
Selecting pseudo-absence data for presence-only distribution modeling:
how far should you stray from what you know? *Ecological Modelling*,
220, 589–594.
[doi:10.1016/j.ecolmodel.2008.11.010](https://doi.org/10.1016/j.ecolmodel.2008.11.010)

## Examples

``` r
env <- sdmApp_read_layers(system.file("extdata", "bio1.tif",
  package = "sdmApp"
))
occ <- utils::read.csv2(system.file("extdata", "Niakhar.csv",
  package = "sdmApp"
))
presence <- occ[occ$Faidherbia.albida == 1, c("X_WGS84", "Y_WGS84")]
# Background within 2 km of the presences.
table_2km <- sdmApp_background(presence[1:50, ], env,
  n = 200, species = "Faidherbia albida", buffer = 2
)
table(table_2km$Faidherbia.albida)
#> 
#>   0   1 
#> 200  50 
```
