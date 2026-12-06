# hnsw -------------------------------------------------------------------------

#' HNSW index
#'
#' @description
#' Hierarchical navigable small world graph. The usual first choice: high
#' recall at low query latency. Raise `ef_search` for recall at query time,
#' `ef_construction` for a better graph at build time.
#'
#' Nodes are inserted in parallel, so two builds with the same `seed` give
#' slightly different graphs. Need bit-identical results? Build with
#' `ann_set_threads(1L)`.
#'
#' @references
#' Malkov YA, Yashunin DA (2020). Efficient and robust approximate nearest
#' neighbor search using hierarchical navigable small world graphs. *IEEE
#' Transactions on Pattern Analysis and Machine Intelligence*, 42, 824-836.
#' \doi{10.1109/TPAMI.2018.2889473}
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- HnswIndex$new(x, metric = "cosine")
#' idx$ef_search <- 100L
#' res <- idx$predict(x[1:5, ], k = 10L)
#'
#' @export
HnswIndex <- R6::R6Class(
  "HnswIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of
    #' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
    #' @param m Integer. Edges per node on the upper layers, `2 * m` on layer
    #' 0. 16 suits most data; 32 to 48 helps in high dimensions.
    #' @param ef_construction Integer. Candidate list width during the build.
    #' Better graph, slower build, no cost at query time.
    #' @param ef_search Integer. Beam width at query time. Raised to `k`
    #' internally if smaller. Can be changed after the build.
    #' @param seed Integer. Fixes the layer assignment.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
      m = 16L,
      ef_construction = 200L,
      ef_search = 50L,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "hnsw"
      private$set_metric(
        metric,
        c("euclidean", "sqeuclidean", "cosine", "manhattan")
      )
      checkmate::qassert(m, "X1[2,)")
      checkmate::qassert(ef_construction, "X1[1,)")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_hnsw_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(m),
          as.integer(ef_construction),
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      self$ef_search <- ef_search
    }
  ),
  active = list(
    #' @field ef_search Integer. Beam width at query time.
    ef_search = function(value) {
      if (missing(value)) {
        return(private$.ef_search)
      }
      private$.ef_search <- .as_knob(
        value,
        null_ok = FALSE,
        .var.name = "ef_search"
      )
    }
  ),
  private = list(
    .ef_search = NULL,
    knobs = function() list(ef_search = private$.ef_search),
    query = function(newdata, k, return_dist, verbose) {
      rs_hnsw_query(
        private$ptr,
        newdata,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_hnsw_self(
        private$ptr,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)

# nndescent --------------------------------------------------------------------

#' NN-Descent index
#'
#' @description
#' Builds the kNN graph directly by iterative local join. Want the kNN graph of
#' the data itself (UMAP, clustering)? `$extract_knn()` hands back the
#' converged graph without any search, far cheaper than `$query_self()`. It
#' reads the full kNN graph: `diversify_prob` only prunes the graph that
#' queries walk. Only need the graph and never query? [knn_graph_nndescent()]
#' builds it without keeping an index around.
#'
#' @references
#' Dong W, Charikar M, Li K (2011). Efficient k-nearest neighbor graph
#' construction for generic similarity measures. *Proceedings of the 20th
#' International Conference on World Wide Web*, 577-586.
#' \doi{10.1145/1963405.1963487}
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- NNDescentIndex$new(x, k_graph = 15L)
#' knn <- idx$extract_knn()
#'
#' @export
NNDescentIndex <- R6::R6Class(
  "NNDescentIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of
    #' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
    #' @param k_graph Integer. Neighbours per node in the graph being built.
    #' @param delta Numeric. Convergence threshold: descent stops once the
    #' fraction of updated edges falls below it.
    #' @param diversify_prob Numeric between 0 and 1. Probability of pruning an
    #' occluded edge after descent. `0` disables pruning.
    #' @param max_iter Integer or `NULL`. Iteration cap. `NULL` uses
    #' `max(round(log2(n)), 5)`.
    #' @param max_candidates Integer or `NULL`. Neighbours sampled per node per
    #' local join. `NULL` uses `min(k_graph, 60)`.
    #' @param n_trees Integer or `NULL`. Random projection trees for the seed
    #' graph. `NULL` uses `min(5 + round(sqrt(n) / 20), 64)`.
    #' @param epsilon Numeric or `NULL`. Search bound relaxation at query time:
    #' the walk stops once no candidate lies within the current kth distance
    #' relaxed by `epsilon`. Higher gives more recall, slower queries. `NULL`
    #' uses 0.2. Can be changed after the build.
    #' @param seed Integer. Fixes the seed graph and the sampling.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
      k_graph = 15L,
      delta = 0.001,
      diversify_prob = 0,
      max_iter = NULL,
      max_candidates = NULL,
      n_trees = NULL,
      epsilon = NULL,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "nndescent"
      private$set_metric(
        metric,
        c("euclidean", "sqeuclidean", "cosine", "manhattan")
      )
      checkmate::qassert(k_graph, "X1[1,)")
      checkmate::qassert(delta, "N1[0,1]")
      checkmate::qassert(diversify_prob, "N1[0,1]")
      max_iter <- .as_knob(max_iter, .var.name = "max_iter")
      max_candidates <- .as_knob(max_candidates, .var.name = "max_candidates")
      n_trees <- .as_knob(n_trees, .var.name = "n_trees")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_nndescent_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(k_graph),
          as.double(delta),
          as.double(diversify_prob),
          max_iter,
          max_candidates,
          n_trees,
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      private$.k_graph <- as.integer(k_graph)
      self$epsilon <- epsilon
    },

    #' @description
    #' The converged kNN graph over the indexed data, read straight off the
    #' index. No search involved.
    #'
    #' @param k Integer or `NULL`. Row length, including the sample itself when
    #' `include_self = TRUE`. `NULL` uses the graph degree `k_graph`.
    #' @param include_self Boolean. Put each sample first at distance 0, as
    #' `$query_self()` does.
    #' @param return_dist Boolean. Return the distances as well.
    #'
    #' @returns A list with `idx` and `dist`, as for `$predict()`, with one row
    #' per indexed sample. Rows the graph cannot fill are `NA` padded.
    extract_knn = function(k = NULL, include_self = TRUE, return_dist = TRUE) {
      private$check_ptr()
      k <- .as_knob(k, .var.name = "k")
      checkmate::qassert(include_self, "B1")
      checkmate::qassert(return_dist, "B1")
      if (is.null(k)) {
        k <- private$.k_graph
      }
      rs_nndescent_extract(
        private$ptr,
        k,
        include_self,
        private$sqrt,
        return_dist
      )
    }
  ),
  active = list(
    #' @field epsilon Numeric or `NULL`. Search bound relaxation at query time.
    epsilon = function(value) {
      if (missing(value)) {
        return(private$.epsilon)
      }
      checkmate::assertNumber(
        value,
        lower = 0,
        finite = TRUE,
        null.ok = TRUE,
        .var.name = "epsilon"
      )
      private$.epsilon <- if (is.null(value)) NULL else as.double(value)
    },
    #' @field k_graph Integer. Degree of the built graph. Read-only.
    k_graph = function(value) {
      if (!missing(value)) {
        stop("`k_graph` is read-only.")
      }
      private$.k_graph
    }
  ),
  private = list(
    .epsilon = NULL,
    .k_graph = NULL,
    knobs = function() {
      list(k_graph = private$.k_graph, epsilon = private$.epsilon)
    },
    query = function(newdata, k, return_dist, verbose) {
      rs_nndescent_query(
        private$ptr,
        newdata,
        k,
        private$.epsilon,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_nndescent_self(
        private$ptr,
        k,
        private$.epsilon,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)

# knn graph --------------------------------------------------------------------

#' kNN graph by NN-Descent, without an index
#'
#' @description
#' Matrix in, kNN graph out. Runs the same descent as [NNDescentIndex], but
#' drops the seeding trees as soon as they are joined and keeps no index, so
#' peak memory stays near the data plus the graph. The graph is not
#' bit-identical to `NNDescentIndex$new(...)$extract_knn()` at the same `seed`,
#' but the recall is the same. Use [NNDescentIndex] if you also want to query
#' the graph with new data.
#'
#' `k_graph` is the number of neighbours the descent finds per sample, the
#' sample itself not counted. With `include_self = TRUE` (the default, as for
#' `$query_self()`) each row starts with the sample itself at distance 0, so
#' the matrices have `k_graph + 1` columns. With `include_self = FALSE` they
#' have `k_graph` columns of true neighbours only.
#'
#' @param data Numeric matrix or data.frame. Samples x features.
#' @param metric String. One of
#' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
#' @param k_graph Integer. Neighbours per sample found by the descent, the
#' sample itself not counted.
#' @param delta Numeric. Convergence threshold: descent stops once the
#' fraction of updated edges falls below it.
#' @param max_iter Integer or `NULL`. Iteration cap. `NULL` uses
#' `max(round(log2(n)), 5)`.
#' @param max_candidates Integer or `NULL`. Neighbours sampled per node per
#' local join. `NULL` uses `min(k_graph, 60)`.
#' @param n_trees Integer or `NULL`. Random projection trees for the seed
#' graph. `NULL` uses `min(5 + round(sqrt(n) / 20), 64)`.
#' @param include_self Boolean. Put each sample first at distance 0, adding
#' one column.
#' @param return_dist Boolean. Return the distances as well.
#' @param seed Integer. Fixes the seed graph and the sampling.
#' @param precision String. `"float"` runs the descent in f32, `"double"` in
#' f64.
#' @param .verbose Boolean or integer. Build progress from Rust: `0` or
#' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
#'
#' @returns A list with:
#' \itemize{
#'   \item idx - Integer matrix, samples x (`k_graph + include_self`), 1-based
#'   neighbour indices sorted by distance. Rows the descent could not fill
#'   are `NA` padded.
#'   \item dist - Double matrix of the same shape with the distances, `Inf`
#'   where `idx` is `NA`. `NULL` if `return_dist = FALSE`.
#' }
#'
#' @references
#' Dong W, Charikar M, Li K (2011). Efficient k-nearest neighbor graph
#' construction for generic similarity measures. *Proceedings of the 20th
#' International Conference on World Wide Web*, 577-586.
#' \doi{10.1145/1963405.1963487}
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' knn <- knn_graph_nndescent(x, k_graph = 15L)
#' dim(knn$idx)
#'
#' @export
knn_graph_nndescent <- function(
  data,
  metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
  k_graph = 15L,
  delta = 0.001,
  max_iter = NULL,
  max_candidates = NULL,
  n_trees = NULL,
  include_self = TRUE,
  return_dist = TRUE,
  seed = 42L,
  precision = c("float", "double"),
  .verbose = FALSE
) {
  metric <- match.arg(metric)
  precision <- match.arg(precision)
  checkmate::assertChoice(
    metric,
    c("euclidean", "sqeuclidean", "cosine", "manhattan")
  )
  checkmate::qassert(k_graph, "X1[1,)")
  checkmate::qassert(delta, "N1[0,1]")
  max_iter <- .as_knob(max_iter, .var.name = "max_iter")
  max_candidates <- .as_knob(max_candidates, .var.name = "max_candidates")
  n_trees <- .as_knob(n_trees, .var.name = "n_trees")
  checkmate::qassert(include_self, "B1")
  checkmate::qassert(return_dist, "B1")
  checkmate::qassert(seed, "X1[0,)")
  checkmate::assertChoice(precision, c("float", "double"))
  .verbose <- .as_verbosity(.verbose)
  spec <- .ann_metrics()[[metric]]

  rs_nndescent_knn_graph(
    .as_ann_matrix(data),
    spec$core,
    as.integer(k_graph),
    as.double(delta),
    max_iter,
    max_candidates,
    n_trees,
    include_self,
    spec$sqrt,
    return_dist,
    as.integer(seed),
    precision,
    .verbose
  )
}

# vamana -----------------------------------------------------------------------

#' Vamana index
#'
#' @description
#' The flat graph from DiskANN: out-degree `r`, pruned in two passes with the
#' relaxed-neighbour rule. Builds slower than [HnswIndex] at its cheapest
#' setting, though the gap closes once you match on recall, and the index is a
#' few per cent smaller.
#'
#' @references
#' Jayaram Subramanya S, et al. (2019). DiskANN: fast accurate billion-point
#' nearest neighbor search on a single node. *Advances in Neural Information
#' Processing Systems*, 32.
#' <https://papers.nips.cc/paper/2019/hash/09853c7fb1d3f8ee67a61b6bf4a7f8e6-Abstract.html>
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- VamanaIndex$new(x)
#' res <- idx$predict(x[1:5, ], k = 10L)
#'
#' @export
VamanaIndex <- R6::R6Class(
  "VamanaIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of
    #' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
    #' @param r Integer. Maximum out-degree.
    #' @param l_build Integer. Candidate list width during the build.
    #' @param alpha_pass1 Numeric. Relaxed-neighbour factor on the first
    #' pruning pass. `1` is the plain rule.
    #' @param alpha_pass2 Numeric. Same on the second pass. Above 1 keeps
    #' longer edges, which keeps the graph navigable from far away.
    #' @param ef_search Integer or `NULL`. Beam width at query time. `NULL`
    #' uses 75. Can be changed after the build.
    #' @param seed Integer. Fixes the entry point and pruning order.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
      r = 48L,
      l_build = 100L,
      alpha_pass1 = 1.0,
      alpha_pass2 = 1.2,
      ef_search = NULL,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "vamana"
      private$set_metric(
        metric,
        c("euclidean", "sqeuclidean", "cosine", "manhattan")
      )
      checkmate::qassert(r, "X1[2,)")
      checkmate::qassert(l_build, "X1[1,)")
      checkmate::qassert(alpha_pass1, "N1[1,)")
      checkmate::qassert(alpha_pass2, "N1[1,)")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_vamana_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(r),
          as.integer(l_build),
          as.double(alpha_pass1),
          as.double(alpha_pass2),
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      self$ef_search <- ef_search
    }
  ),
  active = list(
    #' @field ef_search Integer or `NULL`. Beam width at query time.
    ef_search = function(value) {
      if (missing(value)) {
        return(private$.ef_search)
      }
      private$.ef_search <- .as_knob(value, .var.name = "ef_search")
    }
  ),
  private = list(
    .ef_search = NULL,
    knobs = function() list(ef_search = private$.ef_search),
    query = function(newdata, k, return_dist, verbose) {
      rs_vamana_query(
        private$ptr,
        newdata,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_vamana_self(
        private$ptr,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)

# pipnn ------------------------------------------------------------------------

#' PiPNN index
#'
#' @description
#' Flat graph like [VamanaIndex], built without a single beam search: the data
#' are cut into overlapping leaves by randomised ball carving, every point
#' links to its `leaf_k` nearest in-leaf neighbours (one GEMM per leaf),
#' HashPrune keeps up to `l_max` candidates per node and a final RobustPrune
#' trims to `r`. Searched with the same beam walk as Vamana. Deterministic for
#' a `seed`. Euclidean and cosine only.
#'
#' @references
#' Rubel et al. (2026). PiPNN. *arXiv* 2602.21247.
#' <https://arxiv.org/abs/2602.21247>
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- PipnnIndex$new(x)
#' res <- idx$predict(x[1:5, ], k = 10L)
#'
#' @export
PipnnIndex <- R6::R6Class(
  "PipnnIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of `c("euclidean", "sqeuclidean", "cosine")`.
    #' @param r Integer. Maximum out-degree.
    #' @param alpha Numeric. RobustPrune slack on squared distances. Above 1
    #' keeps longer edges.
    #' @param l_max Integer, at most 255. HashPrune reservoir slots per node.
    #' @param leaf_k Integer. Nearest in-leaf neighbours each point links to,
    #' both ways.
    #' @param c_max Integer. Largest leaf.
    #' @param c_min Integer. Partition children smaller than this are merged.
    #' @param fanout Integer vector. Leaders each point joins, one entry per
    #' recursion depth.
    #' @param replicas Integer. Independent partitions streamed into the same
    #' reservoirs. More gives a better graph and a slower build.
    #' @param random_links Integer. Random candidates added to each node's
    #' final prune, which keeps edges between well separated clusters.
    #' @param ef_search Integer or `NULL`. Beam width at query time. `NULL`
    #' uses 75. Can be changed after the build.
    #' @param seed Integer. Fixes the partitions.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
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
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "pipnn"
      private$set_metric(metric, c("euclidean", "sqeuclidean", "cosine"))
      checkmate::qassert(r, "X1[1,)")
      checkmate::qassert(alpha, "N1[1,)")
      checkmate::qassert(l_max, "X1[1,255]")
      checkmate::qassert(leaf_k, "X1[1,)")
      checkmate::qassert(c_max, "X1[1,)")
      checkmate::qassert(c_min, "X1[1,)")
      checkmate::qassert(fanout, "X+[1,)")
      checkmate::qassert(replicas, "X1[1,)")
      checkmate::qassert(random_links, "X1[0,)")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_pipnn_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(r),
          as.double(alpha),
          as.integer(l_max),
          as.integer(leaf_k),
          as.integer(c_max),
          as.integer(c_min),
          as.integer(fanout),
          as.integer(replicas),
          as.integer(random_links),
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      self$ef_search <- ef_search
    }
  ),
  active = list(
    #' @field ef_search Integer or `NULL`. Beam width at query time.
    ef_search = function(value) {
      if (missing(value)) {
        return(private$.ef_search)
      }
      private$.ef_search <- .as_knob(value, .var.name = "ef_search")
    }
  ),
  private = list(
    .ef_search = NULL,
    knobs = function() list(ef_search = private$.ef_search),
    query = function(newdata, k, return_dist, verbose) {
      rs_pipnn_query(
        private$ptr,
        newdata,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_pipnn_self(
        private$ptr,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)

# nsg --------------------------------------------------------------------------

#' NSG index
#'
#' @description
#' Navigating spreading-out graph. Builds an NN-Descent kNN graph of degree
#' `knn_k` first, then refines it into a sparse monotonic graph. Smallest of
#' the graph indices; pays for it with a double build.
#'
#' @references
#' Fu C, Xiang C, Wang C, Cai D (2019). Fast approximate nearest neighbor
#' search with the navigating spreading-out graph. *Proceedings of the VLDB
#' Endowment*, 12, 461-474. \doi{10.14778/3303753.3303754}
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- NsgIndex$new(x)
#' res <- idx$predict(x[1:5, ], k = 10L)
#'
#' @export
NsgIndex <- R6::R6Class(
  "NsgIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of
    #' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
    #' @param r Integer. Maximum out-degree of the refined graph.
    #' @param l_build Integer. Candidate list width while refining.
    #' @param c Integer. Candidate pool size per node before pruning.
    #' @param knn_k Integer. Degree of the NN-Descent graph built first. Wants
    #' to be comfortably above `r`.
    #' @param ef_search Integer or `NULL`. Beam width at query time. `NULL`
    #' uses 100. Can be changed after the build.
    #' @param seed Integer. Fixes the initial graph and navigating node.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
      r = 32L,
      l_build = 100L,
      c = 500L,
      knn_k = 64L,
      ef_search = NULL,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "nsg"
      private$set_metric(
        metric,
        c("euclidean", "sqeuclidean", "cosine", "manhattan")
      )
      checkmate::qassert(r, "X1[2,)")
      checkmate::qassert(l_build, "X1[1,)")
      checkmate::qassert(c, "X1[1,)")
      checkmate::qassert(knn_k, "X1[1,)")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_nsg_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(r),
          as.integer(l_build),
          as.integer(c),
          as.integer(knn_k),
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      self$ef_search <- ef_search
    }
  ),
  active = list(
    #' @field ef_search Integer or `NULL`. Beam width at query time.
    ef_search = function(value) {
      if (missing(value)) {
        return(private$.ef_search)
      }
      private$.ef_search <- .as_knob(value, .var.name = "ef_search")
    }
  ),
  private = list(
    .ef_search = NULL,
    knobs = function() list(ef_search = private$.ef_search),
    query = function(newdata, k, return_dist, verbose) {
      rs_nsg_query(
        private$ptr,
        newdata,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_nsg_self(
        private$ptr,
        k,
        private$.ef_search,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)

# rnn descent ------------------------------------------------------------------

#' Relative NN-Descent index
#'
#' @description
#' Builds and prunes a navigable graph in one pass, skipping the separate
#' refinement step [NsgIndex] pays for. `r` caps the out-degree, `ef_search`
#' is the recall knob. On Gaussian benchmark data it tops out around 0.97
#' recall, so check it reaches what you need.
#'
#' @references
#' Ono N, Matsui Y (2023). Relative NN-Descent: a fast index construction for
#' graph-based approximate nearest neighbor search. *Proceedings of the 31st
#' ACM International Conference on Multimedia*, 1659-1667.
#' \doi{10.1145/3581783.3612290}
#'
#' @examples
#' x <- generate_clustered_data(1000L, 16L)$data
#' idx <- RnnDescentIndex$new(x)
#' res <- idx$predict(x[1:5, ], k = 10L)
#'
#' @export
RnnDescentIndex <- R6::R6Class(
  "RnnDescentIndex",
  inherit = AnnIndex,
  public = list(
    #' @description
    #' Build the index.
    #'
    #' @param data Numeric matrix or data.frame. Samples x features. An index
    #' pointer is also accepted; [load_ann_index()] uses that path.
    #' @param metric String. One of
    #' `c("euclidean", "sqeuclidean", "cosine", "manhattan")`.
    #' @param s Integer. Neighbours sampled per node per local join.
    #' @param r Integer. Maximum out-degree after pruning.
    #' @param t1 Integer. Outer iterations.
    #' @param t2 Integer. Inner descent iterations per outer one.
    #' @param n_trees Integer or `NULL`. Random projection trees for the seed
    #' graph. `NULL` uses `min(5 + n^0.25 / 2, 16)`.
    #' @param ef_search Integer or `NULL`. Beam width at query time. `NULL`
    #' uses 100. Can be changed after the build.
    #' @param k_search Integer or `NULL`. Neighbours expanded per hop. `NULL`
    #' uses 32, capped at `r`. Can be changed after the build.
    #' @param seed Integer. Fixes the seed graph and the sampling.
    #' @param precision String. `"float"` stores the data as f32, `"double"`
    #' as f64.
    #' @param .verbose Boolean or integer. Build progress from Rust: `0` or
    #' `FALSE` silent, `1` or `TRUE` progress, `2` adds timed build stages.
    initialize = function(
      data,
      metric = c("euclidean", "sqeuclidean", "cosine", "manhattan"),
      s = 20L,
      r = 96L,
      t1 = 4L,
      t2 = 15L,
      n_trees = NULL,
      ef_search = NULL,
      k_search = NULL,
      seed = 42L,
      precision = c("float", "double"),
      .verbose = FALSE
    ) {
      metric <- match.arg(metric)
      precision <- match.arg(precision)
      private$algo <- "rnndescent"
      private$set_metric(
        metric,
        c("euclidean", "sqeuclidean", "cosine", "manhattan")
      )
      checkmate::qassert(s, "X1[1,)")
      checkmate::qassert(r, "X1[2,)")
      checkmate::qassert(t1, "X1[1,)")
      checkmate::qassert(t2, "X1[1,)")
      n_trees <- .as_knob(n_trees, .var.name = "n_trees")
      checkmate::qassert(seed, "X1[0,)")
      checkmate::assertChoice(precision, c("float", "double"))
      .verbose <- .as_verbosity(.verbose)

      ptr <- if (.is_ptr(data)) {
        data
      } else {
        rs_rnndescent_build(
          .as_ann_matrix(data),
          private$core_metric,
          as.integer(s),
          as.integer(r),
          as.integer(t1),
          as.integer(t2),
          n_trees,
          as.integer(seed),
          precision,
          .verbose
        )
      }
      private$attach(ptr)
      self$ef_search <- ef_search
      self$k_search <- k_search
    }
  ),
  active = list(
    #' @field ef_search Integer or `NULL`. Beam width at query time.
    ef_search = function(value) {
      if (missing(value)) {
        return(private$.ef_search)
      }
      private$.ef_search <- .as_knob(value, .var.name = "ef_search")
    },
    #' @field k_search Integer or `NULL`. Neighbours expanded per hop.
    k_search = function(value) {
      if (missing(value)) {
        return(private$.k_search)
      }
      private$.k_search <- .as_knob(value, .var.name = "k_search")
    }
  ),
  private = list(
    .ef_search = NULL,
    .k_search = NULL,
    knobs = function() {
      list(ef_search = private$.ef_search, k_search = private$.k_search)
    },
    query = function(newdata, k, return_dist, verbose) {
      rs_rnndescent_query(
        private$ptr,
        newdata,
        k,
        private$.ef_search,
        private$.k_search,
        private$sqrt,
        return_dist,
        verbose
      )
    },
    query_self_impl = function(k, return_dist, verbose) {
      rs_rnndescent_self(
        private$ptr,
        k,
        private$.ef_search,
        private$.k_search,
        private$sqrt,
        return_dist,
        verbose
      )
    }
  )
)
