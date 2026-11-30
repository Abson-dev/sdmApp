# Download future CMIP6 bioclimatic variables

Bioclimatic variables projected by a CMIP6 climate model (WorldClim 2.1
downscaling), cropped to a longitude/latitude bounding box and named
`bio1` ... `bio19`, like
[`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md).
Needs geodata and an internet connection; downloads are cached.

## Usage

``` r
sdmApp_cmip6(
  extent,
  model,
  ssp,
  time,
  res = 10,
  path = worldclim_cache(),
  template = NULL
)
```

## Arguments

- extent:

  Bounding box `c(xmin, xmax, ymin, ymax)` in degrees.

- model:

  Climate model, for example `"MPI-ESM1-2-HR"`.

- ssp:

  Shared socio-economic pathway: `"126"`, `"245"`, `"370"` or `"585"`.

- time:

  Period: `"2021-2040"`, `"2041-2060"`, `"2061-2080"` or `"2081-2100"`.

- res:

  Resolution in minutes of a degree: 10, 5, 2.5 or 0.5.

- path:

  Folder where the downloads are kept.

- template:

  Optional `SpatRaster` (the current layers): when it has the same
  coordinate reference system but another grid, the layers are resampled
  onto it, so that change maps can be computed.

## Value

A `SpatRaster`.
