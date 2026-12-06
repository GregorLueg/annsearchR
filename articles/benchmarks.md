# Benchmarks against the R ecosystem

How does annsearchR stack up against the nearest neighbour packages R
users actually reach for? We ran the
[ann-benchmarks](https://ann-benchmarks.com) protocol on two of its
standard datasets, plus single cell PCA data, and compared every library
at **equal recall**, not at equal settings. Two libraries with the same
`ef_search` can land at different recall, so “faster at the same
parameters” says little. Instead each library builds once, its
search-time knob is swept, and we read off the best queries per second
(QPS) it reaches at recall@10 of 0.90, 0.95 and 0.99.

These are numbers from one machine on one day with annsearchR 0.4.0
(ann-search-rs 0.14.0), frozen here rather than rebuilt with the
package. Everything needed to rerun them is in

[`inst/benchmarks/`](https://github.com/bixverse/annsearchR/tree/main/inst/benchmarks).

## Setup

- **Machine:** Apple M1 Max, 10 cores (8 performance, 2 efficiency),
  macOS.
- **Datasets:**
  [Fashion-MNIST](https://github.com/zalandoresearch/fashion-mnist),
  60,000 x 784 (28 x 28 greyscale product photos), and SIFT-128,
  1,000,000 x 128 (local image descriptors). Both use 10,000 held-out
  queries, k = 10, Euclidean distance and the ground truth that ships
  with the HDF5 files.
- **Matched build parameters:** HNSW at M = 16 and ef_construction =
  200; Annoy at 50 trees; NN-Descent graphs of degree 30. PiPNN at the
  crate defaults (out-degree 32).
- **Swept at query time:** HNSW and PiPNN `ef_search` from 10 to 640;
  Annoy `search_k` from 500 to 50,000; IVF `nprobe` from 2 to 128; both
  NN-Descent libraries `epsilon` from 0 to 1 (0 to 0.3 on Fashion-MNIST,
  0 to 0.5 on Tahoe 1M, which already reach recall 0.99 there).
- **Libraries:** annsearchR (Rust, via ann-search-rs), RcppHNSW
  (hnswlib), RcppAnnoy (Spotify’s Annoy), BiocNeighbors (KMKNN, plus
  hnswlib and Annoy), rnndescent (NN-Descent), FNN and RANN (exact
  kd-trees).

Each point is a single timed run over all 10,000 queries. Two repeat
runs of the Fashion-MNIST sweep agreed within about 5% for most points,
but one rnndescent point moved 1.5x between runs. Two SIFT runs put HNSW
and IVF within 10% of each other and PiPNN within 16%. Read gaps that
small as ties.

## Results

Each panel is one algorithm family. Up and to the right is better. The
dashed line is annsearchR’s exact brute-force search: an approximate
index below it isn’t worth building on that data.

### Fashion-MNIST, 10 threads

![](figures/fashion-mnist-784-euclidean_t10.png)

Recall vs queries per second on Fashion-MNIST with 10 threads, one panel
per algorithm family

| Method     | Library              | Build (s) | QPS @ 0.90 | QPS @ 0.95 | QPS @ 0.99 |
|------------|----------------------|----------:|-----------:|-----------:|-----------:|
| hnsw       | **annsearchR**       |       3.6 |     88,496 |     64,516 |     43,290 |
| hnsw       | RcppHNSW             |       8.7 |     42,017 |     30,120 |     19,724 |
| hnsw       | BiocNeighbors        |      67.3 |     13,605 |     13,605 |     13,605 |
| nndescent  | **annsearchR**       |       1.9 |     99,010 |     82,645 |     34,483 |
| nndescent  | rnndescent           |      14.7 |     16,103 |     14,948 |     11,403 |
| pipnn      | **annsearchR**       |       0.6 |     75,188 |     54,348 |     40,650 |
| ivf        | **annsearchR**       |       0.4 |    117,647 |    117,647 |     99,010 |
| annoy      | **annsearchR**       |       1.7 |     22,272 |     22,272 |     11,148 |
| annoy      | RcppAnnoy (threaded) |      16.3 |     11,534 |      5,974 |      3,453 |
| annoy      | BiocNeighbors        |      15.7 |      4,885 |      4,885 |        n/a |
| exhaustive | **annsearchR**       |       0.2 |     16,807 |     16,807 |     16,807 |
| kmknn      | **annsearchR**       |       0.4 |     24,691 |     24,691 |     24,691 |
| kmknn      | BiocNeighbors        |     116.1 |        785 |        785 |        785 |
| kd_tree    | RANN                 |        \- |         30 |         30 |         30 |
| kd_tree    | FNN                  |        \- |         30 |         30 |         30 |

### SIFT-128, 10 threads

![](figures/sift-128-euclidean_t10.png)

Recall vs queries per second on SIFT-128 with 10 threads, one panel per
algorithm family

| Method     | Library              | Build (s) | QPS @ 0.90 | QPS @ 0.95 | QPS @ 0.99 |
|------------|----------------------|----------:|-----------:|-----------:|-----------:|
| hnsw       | **annsearchR**       |      44.7 |     80,000 |     46,948 |     26,247 |
| hnsw       | RcppHNSW             |      84.3 |     39,526 |     23,981 |     13,141 |
| hnsw       | BiocNeighbors        |     558.0 |     24,390 |     24,390 |        n/a |
| nndescent  | **annsearchR**       |      17.8 |    108,696 |     53,763 |     13,812 |
| nndescent  | rnndescent           |     197.9 |      1,715 |      1,511 |      1,511 |
| pipnn      | **annsearchR**       |       5.2 |     65,789 |     40,161 |     21,834 |
| ivf        | **annsearchR**       |       1.0 |     79,365 |     68,027 |     52,356 |
| annoy      | **annsearchR**       |       6.9 |     12,500 |      7,163 |      3,427 |
| annoy      | BiocNeighbors        |      78.7 |      8,711 |        n/a |        n/a |
| annoy      | RcppAnnoy (threaded) |      83.2 |      7,570 |      4,787 |      1,436 |
| exhaustive | **annsearchR**       |       0.4 |      3,510 |      3,510 |      3,510 |
| kmknn      | **annsearchR**       |       1.0 |      9,950 |      9,950 |      9,950 |
| kmknn      | BiocNeighbors        |     859.1 |        255 |        255 |        255 |
| kd_tree    | RANN                 |        \- |          6 |          6 |          6 |
| kd_tree    | FNN                  |        \- |          5 |          5 |          5 |

### Fashion-MNIST, 1 thread

The ann-benchmarks convention, and the fair fight for the
single-threaded RcppAnnoy, FNN and RANN.

![](figures/fashion-mnist-784-euclidean_t1.png)

Recall vs queries per second on Fashion-MNIST with 1 thread, one panel
per algorithm family

| Method     | Library        | Build (s) | QPS @ 0.90 | QPS @ 0.95 | QPS @ 0.99 |
|------------|----------------|----------:|-----------:|-----------:|-----------:|
| hnsw       | **annsearchR** |      16.2 |     23,923 |     16,611 |     10,493 |
| hnsw       | RcppHNSW       |      66.1 |      5,764 |      4,114 |      2,769 |
| hnsw       | BiocNeighbors  |      66.9 |      1,772 |      1,772 |      1,772 |
| nndescent  | **annsearchR** |       9.4 |     25,445 |     21,053 |      7,831 |
| nndescent  | rnndescent     |      77.1 |      3,864 |      3,416 |      2,519 |
| pipnn      | **annsearchR** |       2.4 |     20,000 |     14,599 |      9,699 |
| ivf        | **annsearchR** |       0.5 |     34,247 |     34,247 |     29,851 |
| annoy      | **annsearchR** |       5.8 |      4,476 |      4,476 |      2,182 |
| annoy      | RcppAnnoy      |      15.9 |      1,516 |        799 |        435 |
| annoy      | BiocNeighbors  |      15.4 |        612 |        612 |        n/a |
| exhaustive | **annsearchR** |       0.1 |      5,935 |      5,935 |      5,935 |
| kmknn      | **annsearchR** |       0.6 |      6,101 |      6,101 |      6,101 |
| kmknn      | BiocNeighbors  |     116.3 |        100 |        100 |        100 |
| kd_tree    | RANN           |        \- |         31 |         31 |         31 |
| kd_tree    | FNN            |        \- |         30 |         30 |         30 |

## What the numbers say

- **HNSW:** annsearchR runs about 2x the queries per second of RcppHNSW
  at every recall target on both datasets with 10 threads, and builds
  1.9 to 2.4x faster. Recall at the same `ef_search` is within about
  0.02 of RcppHNSW’s, so the graphs are of the same quality; the Rust
  search is just quicker. On one thread the gap widens to 3.8 to 4.2x:
  RcppHNSW gains more from extra threads than annsearchR does.
- **IVF:** builds in 0.4 s on Fashion-MNIST and 1.0 s on SIFT and, with
  10 threads, is the fastest index at every recall target on
  Fashion-MNIST and at 0.95 and 0.99 on SIFT. NN-Descent wins at recall
  0.90 on SIFT. No other R package ships IVF.
- **NN-Descent:** against rnndescent, 6x faster at recall 0.90 on
  Fashion-MNIST and 63x on SIFT, with builds 8 to 11x faster. At recall
  0.99 the gap closes to 3x and 9x.
- **PiPNN:** the fastest graph build here, 6x quicker than HNSW on
  Fashion-MNIST and 9x on SIFT, because it never runs a beam search
  while building. It gives up 6 to 18% of HNSW’s QPS at the same recall.
  No other R package ships it.
- **Annoy:** RcppAnnoy has no threaded query of its own. The
  “(threaded)” rows do what Seurat does: save the index to a temporary
  file and search it from C++ over a RcppThread pool (an idea from
  uwot), save cost included. annsearchR still does 1.5 to 3.7x the QPS
  and builds 10 to 12x faster.
- **Exact search:** annsearchR’s KMKNN is its fastest exact search on 10
  threads: 1.5x its own brute force on Fashion-MNIST and 2.8x on SIFT,
  and 31 to 39x BiocNeighbors’ KMKNN. On one thread the two are level.
  Both beat the single-threaded FNN and RANN kd-trees by a mile, about
  560x for brute force on Fashion-MNIST.
- **Builds:** BiocNeighbors builds its HNSW, Annoy and KMKNN indices on
  one thread whatever `num.threads` says, which is where its 9.3 and
  14.3 minute SIFT builds come from.

## Single cell: Tahoe PCA

Queries per second on held-out points is the ann-benchmarks question.
Single cell asks a different one: how long until I have the kNN graph
over all my cells? Every UMAP and Leiden run starts from that graph. In
the big R frameworks it comes from Annoy: Seurat’s `FindNeighbors()`
builds it with RcppAnnoy, scrapper’s `buildSnnGraph()` with
BiocNeighbors’ Annoy. Both build the 50 trees on one thread. So here’s
the time to the graph on real data, followed by the usual sweep.

- **Data:** one plate of Tahoe-100M, 2,857,393 cells, 32 principal
  components. Random subsets of 500k and 1M cells, plus 10,000 held-out
  cells for the query sweep. Built by `prep_tahoe.R` in the same HDF5
  layout as the ann-benchmarks files.
- **Settings:** k = 15, Euclidean distance, 10 threads, same machine and
  same build parameters as above.

### Time to the full kNN graph

Each point is build plus self-query, from the raw matrix to the k = 15
graph over every cell, each cell counted as its own first neighbour.
Every index builds once and its search knob gets swept. NN-Descent has
no search step: the graph falls out of the descent, either read off the
index (`$extract_knn()`) or from
[`knn_graph_nndescent()`](https://bixverse.github.io/annsearchR/reference/knn_graph_nndescent.md),
which never keeps an index around. Recall comes from 10,000 random cells
against the exact graph.

Seconds to the full graph at each recall target:

| Method | Library | 500k @ 0.90 | 500k @ 0.95 | 500k @ 0.99 | 1M @ 0.90 | 1M @ 0.95 | 1M @ 0.99 |
|----|----|---:|---:|---:|---:|---:|---:|
| ivf | **annsearchR** | 1.0 | 1.0 | 1.2 | 2.6 | 2.6 | 3.0 |
| pipnn | **annsearchR** | 1.9 | 1.9 | 2.3 | 4.1 | 4.1 | 5.1 |
| nndescent, `$extract_knn()` | **annsearchR** | 1.8 | 1.8 | 1.8 | 4.6 | 4.6 | 4.6 |
| nndescent, [`knn_graph_nndescent()`](https://bixverse.github.io/annsearchR/reference/knn_graph_nndescent.md) | **annsearchR** | 1.9 | 1.9 | 1.9 | 5.0 | 5.0 | 5.0 |
| kmknn (exact) | **annsearchR** | 3.7 | 3.7 | 3.7 | 10.2 | 10.2 | 10.2 |
| annoy | **annsearchR** | 3.6 | 6.4 | 6.4 | 8.5 | 15.3 | 23.1 |
| hnsw | **annsearchR** | 7.4 | 7.4 | 8.4 | 18.2 | 18.7 | 23.8 |
| annoy | RcppAnnoy (threaded) | 25.4 | 28.5 | 35.5 | 62.4 | 78.8 | 101.3 |

- **Annoy is the slow part of the pipeline.** RcppAnnoy needs 62 s for
  the 1M graph at recall 0.90, most of it the single-threaded build.
  annsearchR’s own Annoy gets there in 8.5 s.
- **Exact beats approximate.** KMKNN gets the exact graph over 1M cells
  in 10.2 s, 6x faster than RcppAnnoy at recall 0.90.
- **NN-Descent is the no-brainer.** 0.995 recall in 4.6 s at 1M, nothing
  to tune.
  [`knn_graph_nndescent()`](https://bixverse.github.io/annsearchR/reference/knn_graph_nndescent.md)
  is a touch slower than `$extract_knn()` now, but it never holds the
  index, so it wins on peak memory.
- **PiPNN gets there first among the graph indices**, 4.1 s at recall
  0.96 on 1M cells: a 3.3 s build, then the self-query.
- **IVF is the fastest at every recall target**, 24x RcppAnnoy at 1M and
  recall 0.90.
- **HNSW is the wrong tool for this job.** Its query is nearly free, but
  the 16.1 s build dominates when you only want one graph.

### Queries per second, 1M cells

The ann-benchmarks protocol on the 1M subset, with 10,000 held-out cells
as queries and recall@15.

![](figures/tahoe-1m-32-euclidean_t10.png)

Recall vs queries per second on Tahoe 1M with 10 threads, one panel per
algorithm family

| Method     | Library              | Build (s) | QPS @ 0.90 | QPS @ 0.95 | QPS @ 0.99 |
|------------|----------------------|----------:|-----------:|-----------:|-----------:|
| hnsw       | **annsearchR**       |      15.9 |    344,828 |    212,766 |    125,000 |
| hnsw       | RcppHNSW             |      22.4 |    128,205 |    128,205 |     69,444 |
| hnsw       | BiocNeighbors        |     154.4 |     74,074 |     74,074 |     74,074 |
| nndescent  | **annsearchR**       |       7.9 |    384,615 |    270,270 |     90,909 |
| nndescent  | rnndescent           |     150.4 |      1,844 |      1,844 |      1,771 |
| pipnn      | **annsearchR**       |       3.2 |    232,558 |    172,414 |    108,696 |
| ivf        | **annsearchR**       |       0.4 |    222,222 |    222,222 |    204,082 |
| annoy      | **annsearchR**       |       2.2 |     80,645 |     41,667 |     28,169 |
| annoy      | RcppAnnoy (threaded) |      39.5 |     27,778 |     19,120 |     13,624 |
| annoy      | BiocNeighbors        |      35.5 |     13,316 |     13,316 |     13,316 |
| exhaustive | **annsearchR**       |       0.1 |      4,303 |      4,303 |      4,303 |
| kmknn      | **annsearchR**       |       0.5 |     68,027 |     68,027 |     68,027 |
| kmknn      | BiocNeighbors        |     125.5 |     15,221 |     15,221 |     15,221 |
| kd_tree    | RANN                 |        \- |        144 |        144 |        144 |
| kd_tree    | FNN                  |        \- |        136 |        136 |        136 |

Same picture as ann-benchmarks: annsearchR’s Annoy does 2 to 3x the QPS
of RcppAnnoy and builds 18x faster, HNSW is 1.7 to 2.7x RcppHNSW,
NN-Descent 51 to 209x rnndescent, and BiocNeighbors’ single-threaded
builds take 2 to 2.6 minutes at 1M. NN-Descent overtakes HNSW at recall
0.90 and 0.95 here; PiPNN trails HNSW by 13 to 33% on QPS but builds 5x
faster.

## Caveats

- **Brute force isn’t single-core even on “1 thread”.** On macOS the
  exhaustive index runs large batches through Apple Accelerate. At “1
  thread” it worked out to roughly 574 GFLOP/s on Fashion-MNIST, far
  more than one core can do, so read its 1-thread numbers as
  Accelerate’s. The approximate indices don’t use that path.
- **BiocNeighbors HNSW and Annoy are single points.** Its prebuilt index
  bakes the search parameter in, so sweeping it would mean one rebuild
  per point. We matched it to the middle of the sweep instead
  (`ef.search = 80`, `search_k = 5,000`).
- **rnndescent spends its time per query, not in the search.** Its QPS
  stays flat from `epsilon` 0 to 0.3 while recall climbs from 0.59 to
  0.99 on SIFT; only beyond that does the search itself start to cost. A
  fixed cost per call is about 0.25 s, about 5% of a 10,000-query call;
  the rest is roughly 0.44 ms per query regardless of `epsilon`. Where
  exactly that goes is inside its C++ code and wasn’t profiled further.
- **SIFT ground truth:** annsearchR’s exhaustive search reaches recall
  0.9993 against the file’s own ground truth, not 1.0000. Ties between
  integer-valued descriptors are the likely reason; nothing in the
  tables depends on it.

## Rerunning

``` sh
# downloads the HDF5 files once into tools::R_user_dir("annsearchR", "cache")
Rscript inst/benchmarks/bench_ann_benchmarks.R fashion-mnist-784-euclidean 10
Rscript inst/benchmarks/bench_ann_benchmarks.R sift-128-euclidean 10

# Tahoe: build the HDF5 files from a cells x 32 PCA matrix, then sweep and
# time the full kNN graph
Rscript inst/benchmarks/prep_tahoe.R pca_data.qs2 <cache dir>
Rscript inst/benchmarks/bench_ann_benchmarks.R tahoe-1m-32-euclidean 10
Rscript inst/benchmarks/bench_knn_graph.R tahoe-1m-32-euclidean 10

# plots from inst/benchmarks/results/*_sweep.csv
Rscript inst/benchmarks/plot_results.R
```

On SIFT the index builds alone add up to about 32 minutes on the machine
above, most of it in the single-threaded BiocNeighbors and RcppAnnoy
builds.
