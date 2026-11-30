# Add background points to presences

Presence points plus random background (pseudo-absence) points drawn
from the cells of `env` holding no presence.

## Usage

``` r
sdmApp_background(presence, env, n = 1000, species = "species", seed = 1)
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

## Value

A data frame with `x`, `y` and the 0/1 species column.
