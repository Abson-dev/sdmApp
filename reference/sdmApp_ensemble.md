# Ensemble of fitted models

Weighted average of models fitted with
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
(Araujo and New 2007). Each model's map is rescaled to \[0, 1\] and
weighted by its mean cross-validated AUC or TSS, or equally. Models
whose mean AUC is below `min_auc` are left out. The ensemble is
evaluated on the weighted average of the members' out-of-fold
predictions, which are out-of-sample.

## Usage

``` r
sdmApp_ensemble(fits, weight = c("auc", "tss", "equal"), min_auc = 0.5)
```

## Arguments

- fits:

  A list of `sdmApp_fit` objects fitted on the same grid (`NULL`
  elements are dropped).

- weight:

  `"auc"`, `"tss"` or `"equal"`.

- min_auc:

  Models with a lower mean AUC are left out.

## Value

An object of class `sdmApp_ensemble`: a list with the `members` and
their `member_weights`, a `weights` table, out-of-fold `metrics`, the
`threshold`, the `settings` used, the same maps as
[`sdmApp_fit()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_fit.md)
and the `uncertainty` and `agreement` maps.

## Details

Two maps show where the members disagree: the weighted standard
deviation of their rescaled predictions (`uncertainty`), and the
weighted share of members predicting presence with their own threshold
(`agreement`, the committee average of Araujo and New 2007): 0 or 1
where they all agree, intermediate values where they do not.

## References

Araujo, M. B. and New, M. (2007). Ensemble forecasting of species
distributions. *Trends in Ecology and Evolution*, 22, 42–47.
[doi:10.1016/j.tree.2006.09.010](https://doi.org/10.1016/j.tree.2006.09.010)
