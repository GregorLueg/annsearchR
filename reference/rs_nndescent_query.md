# Query an NN-Descent index

**\[experimental\]** Use the `$predict()` method instead.

## Usage

``` r
rs_nndescent_query(ptr, data, k, epsilon, sqrt, return_dist, verbose)
```

## Arguments

- ptr:

  External pointer to the index.

- data:

  Numeric matrix. Queries x features.

- k:

  Integer. Number of neighbours.

- epsilon:

  Numeric or `NULL`. Search bound relaxation at query time.

- sqrt:

  Boolean. Square root the distances (true Euclidean).

- return_dist:

  Boolean. Return the distances.

- verbose:

  Integer. 0 silent, 1 progress, 2 detailed.

## Value

A list with `idx` (1-based integer matrix) and `dist` (double matrix or
`NULL`).
