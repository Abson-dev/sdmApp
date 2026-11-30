# Broken-stick rule

Number of eigenvalues that explain more variance than expected if the
total variance were split at random (the broken-stick model, Jackson
1993). Used by
[`sdmApp_enfa()`](https://abson-dev.github.io/sdmApp/reference/sdmApp_enfa.md)
to count the significant factors.

## Usage

``` r
sdmApp_broken_stick(eigenvalues, sequential = FALSE)
```

## Arguments

- eigenvalues:

  Numeric vector of eigenvalues.

- sequential:

  Logical. Count only the leading run of eigenvalues that pass the test?

## Value

An integer: the number of eigenvalues retained.

## Details

The \\j\\-th of \\k\\ eigenvalues is retained when its share of the
total exceeds \\\frac{1}{k}\sum\_{i=j}^{k} 1/i\\. By default every such
eigenvalue is counted, which is the convention of CENFA. With
`sequential = TRUE` counting stops at the first eigenvalue that fails
the test, as recommended by Jackson (1993); this is stricter and assumes
the eigenvalues are sorted in decreasing order.

## References

Jackson, D. A. (1993). Stopping rules in principal components analysis:
a comparison of heuristical and statistical approaches. *Ecology*,
74(8), 2204–2214.

## Examples

``` r
sdmApp_broken_stick(c(5, 2, 1, 0.5))
#> [1] 1
# Equal eigenvalues: CENFA's convention retains the last two.
sdmApp_broken_stick(c(1, 1, 1, 1))
#> [1] 2
sdmApp_broken_stick(c(1, 1, 1, 1), sequential = TRUE)
#> [1] 0
```
