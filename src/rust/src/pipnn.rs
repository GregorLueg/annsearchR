//! PiPNN: a flat graph built from overlapping leaf partitions, one GEMM per
//! leaf, HashPrune and a final RobustPrune. No beam searches during the build.

use ann_search_rs::cpu::pipnn::PipnnParams;
use ann_search_rs::prelude::parse_annsearch_verbosity;
use ann_search_rs::{build_pipnn_index, query_pipnn_index, query_pipnn_self};
use extendr_api::prelude::*;
use extendr_api::Result;

use crate::convert::opt_usize;
use crate::handle::{build_prec, query_prec, self_prec, AnnIndex};

/// Build a PiPNN index
///
/// @description
/// `r lifecycle::badge("experimental")`
/// Use [PipnnIndex] instead.
///
/// @param data Numeric matrix. Samples x features.
/// @param metric String. One of `c("euclidean", "cosine")`.
/// @param r Integer. Maximum out-degree.
/// @param alpha Numeric. RobustPrune slack.
/// @param l_max Integer. HashPrune reservoir slots per node.
/// @param leaf_k Integer. Nearest in-leaf neighbours each point links to.
/// @param c_max Integer. Largest leaf.
/// @param c_min Integer. Partition children below this are merged.
/// @param fanout Integer vector. Leaders each point joins, per recursion depth.
/// @param replicas Integer. Independent partitions.
/// @param random_links Integer. Random candidates per node in the final prune.
/// @param seed Integer. Random seed.
/// @param precision String. `"float"` or `"double"`.
/// @param verbose Integer. 0 silent, 1 progress, 2 detailed.
///
/// @returns External pointer to the index.
///
/// @keywords internal
#[extendr]
#[allow(clippy::too_many_arguments)]
fn rs_pipnn_build(
    data: RMatrix<f64>,
    metric: &str,
    r: i32,
    alpha: f64,
    l_max: i32,
    leaf_k: i32,
    c_max: i32,
    c_min: i32,
    fanout: Vec<i32>,
    replicas: i32,
    random_links: i32,
    seed: i32,
    precision: &str,
    verbose: i32,
) -> Result<ExternalPtr<AnnIndex>> {
    let verbosity = parse_annsearch_verbosity(verbose as usize);
    let seed = seed as usize;
    let params = PipnnParams {
        r: r as usize,
        alpha: alpha as f32,
        l_max: l_max as usize,
        leaf_k: leaf_k as usize,
        c_max: c_max as usize,
        c_min: c_min as usize,
        fanout: fanout.into_iter().map(|f| f as usize).collect(),
        replicas: replicas as usize,
        random_links: random_links as usize,
        ..PipnnParams::default()
    };
    build_prec!(data, precision, Pipnn, |mat| build_pipnn_index(
        mat,
        Some(params),
        metric,
        seed,
        verbosity
    ))
}

/// Query a PiPNN index
///
/// @description
/// `r lifecycle::badge("experimental")`
/// Use the `$predict()` method instead.
///
/// @param ptr External pointer to the index.
/// @param data Numeric matrix. Queries x features.
/// @param k Integer. Number of neighbours.
/// @param ef_search Integer or `NULL`. Beam width at query time.
/// @param sqrt Boolean. Square root the distances (true Euclidean).
/// @param return_dist Boolean. Return the distances.
/// @param verbose Integer. 0 silent, 1 progress, 2 detailed.
///
/// @returns A list with `idx` (1-based integer matrix) and `dist` (double
/// matrix or `NULL`).
///
/// @keywords internal
#[extendr]
fn rs_pipnn_query(
    ptr: ExternalPtr<AnnIndex>,
    data: RMatrix<f64>,
    k: i32,
    ef_search: Nullable<i32>,
    sqrt: bool,
    return_dist: bool,
    verbose: i32,
) -> Result<Robj> {
    let verbosity = parse_annsearch_verbosity(verbose as usize);
    let (k, ef_search) = (k as usize, opt_usize(ef_search));
    query_prec!(ptr, Pipnn, "pipnn", data, k, sqrt, |idx, q| {
        query_pipnn_index(q, idx, k, ef_search, return_dist, verbosity)
    })
}

/// Self-query a PiPNN index
///
/// @description
/// `r lifecycle::badge("experimental")`
/// Use the `$query_self()` method instead.
///
/// @param ptr External pointer to the index.
/// @param k Integer. Number of neighbours, including the point itself.
/// @param ef_search Integer or `NULL`. Beam width at query time.
/// @param sqrt Boolean. Square root the distances (true Euclidean).
/// @param return_dist Boolean. Return the distances.
/// @param verbose Integer. 0 silent, 1 progress, 2 detailed.
///
/// @returns A list with `idx` (1-based integer matrix) and `dist` (double
/// matrix or `NULL`).
///
/// @keywords internal
#[extendr]
fn rs_pipnn_self(
    ptr: ExternalPtr<AnnIndex>,
    k: i32,
    ef_search: Nullable<i32>,
    sqrt: bool,
    return_dist: bool,
    verbose: i32,
) -> Result<Robj> {
    let verbosity = parse_annsearch_verbosity(verbose as usize);
    let (k, ef_search) = (k as usize, opt_usize(ef_search));
    self_prec!(ptr, Pipnn, "pipnn", k, sqrt, |idx| {
        query_pipnn_self(idx, k, ef_search, return_dist, verbosity)
    })
}

extendr_module! {
    mod pipnn;
    fn rs_pipnn_build;
    fn rs_pipnn_query;
    fn rs_pipnn_self;
}
