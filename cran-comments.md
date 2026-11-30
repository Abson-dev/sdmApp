## Resubmission

This resubmission fixes the problem found by the incoming pre-tests of
2026-11-30: a stray control character in the formula of
`sdmApp_broken_stick()`'s help page broke the PDF manual (LaTeX errors,
and the HTML math rendering note). The formula is fixed and the PDF manual
is now built by our continuous integration.

The incoming feasibility NOTE lists author names in DESCRIPTION (Araujo,
Boyce, Hirzel, Valavi, et al.) as possibly misspelled words; they are the
correct spellings of the cited references.

## Archived package

sdmApp was archived on 2024-02-10 because check problems were not
corrected in time, after an earlier archival on 2021-07-06 caused by its
dependency on the archived package CENFA. This version (0.1.0) fixes both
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
  `sdmApp_cmip6()`) have no runnable examples and their tests are skipped
  on CRAN, as they need an internet connection. Downloads are cached in
  `tools::R_user_dir("sdmApp", "cache")`.
* DOIs pointing to Wiley journals may return 403 to automated checks; they
  resolve correctly in a browser.
