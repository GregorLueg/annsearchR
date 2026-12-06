# Build a PiPNN index

**\[experimental\]** Use
[PipnnIndex](https://bixverse.github.io/annsearchR/reference/PipnnIndex.md)
instead.

## Usage

``` r
rs_pipnn_build(
  data,
  metric,
  r,
  alpha,
  l_max,
  leaf_k,
  c_max,
  c_min,
  fanout,
  replicas,
  random_links,
  seed,
  precision,
  verbose
)
```

## Arguments

- data:

  Numeric matrix. Samples x features.

- metric:

  String. One of `c("euclidean", "cosine")`.

- r:

  Integer. Maximum out-degree.

- alpha:

  Numeric. RobustPrune slack.

- l_max:

  Integer. HashPrune reservoir slots per node.

- leaf_k:

  Integer. Nearest in-leaf neighbours each point links to.

- c_max:

  Integer. Largest leaf.

- c_min:

  Integer. Partition children below this are merged.

- fanout:

  Integer vector. Leaders each point joins, per recursion depth.

- replicas:

  Integer. Independent partitions.

- random_links:

  Integer. Random candidates per node in the final prune.

- seed:

  Integer. Random seed.

- precision:

  String. `"float"` or `"double"`.

- verbose:

  Integer. 0 silent, 1 progress, 2 detailed.

## Value

External pointer to the index.
