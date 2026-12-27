# Download future CMIP6 bioclimatic variables

Bioclimatic variables projected by a CMIP6 climate model (WorldClim 2.1
downscaling), cropped to a longitude/latitude bounding box and named
`bio1` ... `bio19`, like
[`sdmApp_worldclim()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_worldclim.md).
Needs geodata and an internet connection. The global files are
downloaded to `path` and used again by later calls with the same `path`.

## Usage

``` r
sdmApp_cmip6(extent, model, ssp, time, res = 10, path, template = NULL)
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

  Folder where the downloads are written, created if needed. There is no
  default. Use [`tempdir()`](https://rdrr.io/r/base/tempfile.html) to
  keep them for the current session only, or a folder of yours to keep
  them between sessions.

- template:

  Optional `SpatRaster` (the current layers): when it has the same
  coordinate reference system but another grid, the layers are resampled
  onto it, so that change maps can be computed.

## Value

A `SpatRaster`.

## Examples

``` r
if (interactive()) {
  future <- sdmApp_cmip6(c(-17.6, -11.3, 12.2, 16.8),
    model = "MPI-ESM1-2-HR", ssp = "245", time = "2041-2060",
    path = tempdir()
  )
}
```
