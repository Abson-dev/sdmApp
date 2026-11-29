## Resubmission of an archived package

sdmApp was archived on 2024-02-10 because check problems were not
corrected in time, after an earlier archival on 2021-07-06 caused by its
dependency on the archived package CENFA. This version fixes both causes:

* It no longer depends on CENFA: the ecological-niche factor analysis is
  implemented in the package (`sdmApp_enfa()`).
* It no longer depends on the retired rgdal and rgeos packages.

Every dependency is now available on CRAN.

## Test environments

* local: Windows 11, R 4.5.2
* GitHub Actions: ubuntu-latest (devel, release, oldrel-1),
  windows-latest (release), macos-latest (release)

## R CMD check results

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility ... NOTE
  New submission. Package was archived on CRAN.

## Notes

* The shiny interface uses several modelling engines declared in
  `Suggests`; `sdmApp()` checks for them at launch and fails with an
  informative message when they are absent, so examples and tests run
  without them.
