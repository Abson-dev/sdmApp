# True skill statistic

Computes the true skill statistic (TSS = sensitivity + specificity - 1,
Allouche et al. 2006) of a model from its predictions at presence and
absence (or background) points, at the threshold that maximises it.
Unlike Cohen's kappa, the TSS does not depend on prevalence.

## Usage

``` r
sdmApp_tss(presence, absence)
```

## Arguments

- presence:

  Numeric vector: predictions at presence points.

- absence:

  Numeric vector: predictions at absence or background points.

## Value

A list with `tss` (the maximum TSS, between -1 and 1), `threshold` (the
prediction value giving it), `sensitivity` and `specificity` at that
threshold.

## References

Allouche, O., Tsoar, A. and Kadmon, R. (2006). Assessing the accuracy of
species distribution models: prevalence, kappa and the true skill
statistic (TSS). *Journal of Applied Ecology*, 43(6), 1223–1232.
[doi:10.1111/j.1365-2664.2006.01214.x](https://doi.org/10.1111/j.1365-2664.2006.01214.x)

## See also

[`sdmApp_boyce()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_boyce.md)
for presence-only evaluation.

## Examples

``` r
set.seed(1)
sdmApp_tss(presence = runif(50, 0.4, 1), absence = runif(200, 0, 0.6))
#> $tss
#> [1] 0.76
#> 
#> $threshold
#> [1] 0.6042094
#> 
#> $sensitivity
#> [1] 0.76
#> 
#> $specificity
#> [1] 1
#> 
```
