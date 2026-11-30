# Start the sdmApp graphical user interface

Launches the 'shiny' application that lets non-expert R users model
species distribution through a reproducible, point-and-click workflow.

## Usage

``` r
sdmApp(
  maxRequestSize = 50,
  debug = FALSE,
  theme = "IHSN",
  ...,
  shiny.server = FALSE
)
```

## Arguments

- maxRequestSize:

  Numeric. Maximum allowed size, in megabytes, for uploaded files. Must
  be a single positive number. Defaults to 50.

- debug:

  Logical. If `TRUE`, enable 'shiny' debugging options (full stack trace
  and trace).

- theme:

  Character. Style sheet for the interface. One of `"IHSN"` (default),
  `"yeti"`, `"journal"` or `"flatly"`.

- ...:

  Further options (for example `host`, `port` or `launch.browser`)
  passed to the `options` argument of
  [`shiny::shinyApp()`](https://rdrr.io/pkg/shiny/man/shinyApp.html). By
  default the app opens in a web browser.

- shiny.server:

  Logical. If `TRUE`, return the application as a
  [`shiny::shinyApp()`](https://rdrr.io/pkg/shiny/man/shinyApp.html)
  object instead of launching it. Useful for deploying `sdmApp` behind
  shiny-server.

## Value

If `shiny.server = TRUE`, a
[`shiny::shinyApp()`](https://rdrr.io/pkg/shiny/man/shinyApp.html)
object. Otherwise the function is called for its side effect of starting
the interactive interface and returns the value of
[`shiny::runApp()`](https://rdrr.io/pkg/shiny/man/runApp.html)
invisibly. The global [`options()`](https://rdrr.io/r/base/options.html)
that `sdmApp()` sets (`shiny.maxRequestSize`, `shiny.fullstacktrace`,
`shiny.trace`) are restored when the app stops.

## Details

The interface works on terra rasters and sf points and relies on a
number of modelling engines (dismo, randomForest, kernlab and blockCV);
the ecological-niche factor analysis is computed by
[`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md).
Those packages are listed under `Suggests` to keep the installation
footprint small; `sdmApp()` checks that they are available and returns
an informative error listing anything missing. rJava (and Java) is only
needed for the MaxEnt model.

Tuning and null models of slow methods (boosted regression trees,
MaxEnt, random forests, SVMs) run on several CPU cores: by default one
less than the machine has, at most 4. Set `options(sdmApp.cores = n)`
before launching the interface to change it (1 turns parallel computing
off). Results do not depend on the number of cores.

## Author

Aboubacar HEMA

## Examples

``` r
if (interactive()) {
  library(sdmApp)
  sdmApp()
}
```
