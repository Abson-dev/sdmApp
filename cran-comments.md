## Resubmission

Thank you for the review of 0.1.0. This resubmission, numbered 0.2.0 as it
also adds features developed since (see NEWS.md), addresses each point:

* References in the Description are now written as authors (year)
  <doi:...>, and the missing DOI of Hirzel et al. (2002) is added.
* Acronyms in the Description are replaced by their full names (Global
  Biodiversity Information Facility, area under the receiver operating
  characteristic curve).
* Only package and software names are in single quotes ('shiny',
  'blockCV', 'MaxEnt').
* Functions no longer write to the user's home filespace by default:
  `sdmApp_worldclim()` and `sdmApp_cmip6()` (R/sdmApp_data.R) have no
  default `path` any more. Examples, the vignette and tests use
  `tempdir()`, as does the interface unless the user sets a folder. Tests
  draw on a null device, so they leave no Rplots.pdf.
* `par()` is reset after every change in the vignettes, and `options()` in
  the tests. `sdmApp()` now sets its options only while the application
  runs and restores them when it stops, also with `shiny.server = TRUE`.
* In addition, functions that set a seed now restore the user's random
  number generator state on exit.

The incoming feasibility NOTE may list author names in DESCRIPTION
(Araujo, Boyce, Hirzel, Valavi, et al.) as possibly misspelled words; they
are the correct spellings of the cited references.

## Archived package

sdmApp was archived on 2024-02-10 because check problems were not
corrected in time, after an earlier archival on 2021-07-06 caused by its
dependency on the archived package CENFA. This version (0.2.0) fixes both
causes:

* It no longer depends on CENFA: the ecological-niche factor analysis is
  implemented in the package (`sdmApp_enfa()`), and reproduces CENFA's
  results.
* It no longer depends on the retired rgdal and rgeos packages: spatial
  data are handled with terra and sf.

Every dependency is now available on CRAN. The package has also been
extended (see NEWS.md): the modelling workflow of the interface is now
available as exported, documented and tested functions.

## Test environments

* local: Windows 11, R 4.5.2
* GitHub Actions: ubuntu-latest (devel, release, oldrel-1),
  windows-latest (release), macos-latest (release)

## R CMD check results

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility ... NOTE
  New submission. Package was archived on CRAN.

## Notes

* The shiny interface and the modelling functions use several modelling
  engines declared in `Suggests`. `sdmApp()` checks for them at launch,
  and `sdmApp_fit()` stops with an informative message naming the missing
  package, so examples and tests run without them.
* Examples that fit models are wrapped in `\donttest{}` because they take
  a few seconds; they run without error with `--run-donttest`.
* Functions that download data (`sdmApp_gbif()`, `sdmApp_worldclim()`,
  `sdmApp_cmip6()`) have no examples run by checks and their tests are skipped
  on CRAN, as they need an internet connection. Downloads are written to
  the folder given by the user.
* DOIs pointing to Wiley journals may return 403 to automated checks; they
  resolve correctly in a browser.
