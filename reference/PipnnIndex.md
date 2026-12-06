# PiPNN index

Flat graph like
[VamanaIndex](https://bixverse.github.io/annsearchR/reference/VamanaIndex.md),
built without a single beam search: the data are cut into overlapping
leaves by randomised ball carving, every point links to its `leaf_k`
nearest in-leaf neighbours (one GEMM per leaf), HashPrune keeps up to
`l_max` candidates per node and a final RobustPrune trims to `r`.
Searched with the same beam walk as Vamana. Deterministic for a `seed`.
Euclidean and cosine only.

## References

Rubel et al. (2026). PiPNN. *arXiv* 2602.21247.
<https://arxiv.org/abs/2602.21247>

## Super class

[`AnnIndex`](https://bixverse.github.io/annsearchR/reference/AnnIndex.md)
-\> `PipnnIndex`

## Active bindings

- `ef_search`:

  Integer or `NULL`. Beam width at query time.

## Methods

### Public methods

- [`PipnnIndex$new()`](#method-PipnnIndex-initialize)

- [`PipnnIndex$clone()`](#method-PipnnIndex-clone)

Inherited methods

- [`AnnIndex$predict()`](https://bixverse.github.io/annsearchR/reference/AnnIndex.html#method-predict)
- [`AnnIndex$print()`](https://bixverse.github.io/annsearchR/reference/AnnIndex.html#method-print)
- [`AnnIndex$query_self()`](https://bixverse.github.io/annsearchR/reference/AnnIndex.html#method-query_self)
- [`AnnIndex$save()`](https://bixverse.github.io/annsearchR/reference/AnnIndex.html#method-save)

------------------------------------------------------------------------

### `PipnnIndex$new()`

Build the index.

#### Usage

    PipnnIndex$new(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine"),
      r = 32L,
      alpha = 1.2,
      l_max = 64L,
      leaf_k = 3L,
      c_max = 512L,
      c_min = 128L,
      fanout = c(8L, 2L),
      replicas = 1L,
      random_links = 4L,
      ef_search = NULL,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    )

#### Arguments

- `data`:

  Numeric matrix or data.frame. Samples x features. An index pointer is
  also accepted;
  [`load_ann_index()`](https://bixverse.github.io/annsearchR/reference/load_ann_index.md)
  uses that path.

- `metric`:

  String. One of `c("euclidean", "sqeuclidean", "cosine")`.

- `r`:

  Integer. Maximum out-degree.

- `alpha`:

  Numeric. RobustPrune slack on squared distances. Above 1 keeps longer
  edges.

- `l_max`:

  Integer, at most 255. HashPrune reservoir slots per node.

- `leaf_k`:

  Integer. Nearest in-leaf neighbours each point links to, both ways.

- `c_max`:

  Integer. Largest leaf.

- `c_min`:

  Integer. Partition children smaller than this are merged.

- `fanout`:

  Integer vector. Leaders each point joins, one entry per recursion
  depth.

- `replicas`:

  Integer. Independent partitions streamed into the same reservoirs.
  More gives a better graph and a slower build.

- `random_links`:

  Integer. Random candidates added to each node's final prune, which
  keeps edges between well separated clusters.

- `ef_search`:

  Integer or `NULL`. Beam width at query time. `NULL` uses 75. Can be
  changed after the build.

- `seed`:

  Integer. Fixes the partitions.

- `precision`:

  String. `"float"` stores the data as f32, `"double"` as f64.

- `.verbose`:

  Boolean or integer. Build progress from Rust: `0` or `FALSE` silent,
  `1` or `TRUE` progress, `2` adds timed build stages.

------------------------------------------------------------------------

### `PipnnIndex$clone()`

The objects of this class are cloneable with this method.

#### Usage

    PipnnIndex$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.

## Examples

``` r
x <- generate_clustered_data(1000L, 16L)$data
idx <- PipnnIndex$new(x)
res <- idx$predict(x[1:5, ], k = 10L)
```
