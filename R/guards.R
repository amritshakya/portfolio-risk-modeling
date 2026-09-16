# R/guards.R
#
# Lightweight correctness gates for the Stage 1 pipeline (adversarial
# review, item 6). These are structural validation checks only -- they do
# not change any economic methodology, constraint, cost assumption, or
# numeric result. Each function stops execution with a clear message if a
# precondition the rest of the pipeline silently assumes turns out to be
# violated.

suppressMessages(library(xts))

#' Stop unless `dates` is a strictly contiguous sequence of calendar
#' months (no gaps, no duplicates, no reordering).
#'
#' The walk-forward engine assumes each row of the monthly return matrix
#' is exactly one calendar month after the previous row -- a trailing
#' "24-month" estimation window is only actually 24 months of history if
#' the rows are contiguous. A silently dropped month (e.g. from
#' na.omit() inside build_monthly_returns()) would otherwise let that
#' window quietly span more than 24 calendar months without any error.
assert_contiguous_monthly <- function(dates, label = "dates") {
  dates <- as.Date(dates)
  if (length(dates) == 0) {
    stop(label, " is empty; the pipeline requires at least one monthly observation.")
  }
  if (length(dates) == 1) return(invisible(TRUE))  # a single month is trivially contiguous
  ym <- format(dates, "%Y-%m")

  # Build the expected "YYYY-MM" sequence with plain integer year/month
  # arithmetic, NOT Date arithmetic. seq.Date(..., by = "month") on a
  # month-END date (e.g. "2016-01-31") silently overflows short months
  # (Jan 31 + 1 month has no Feb equivalent) and skips them -- e.g.
  # seq(as.Date("2016-01-31"), by = "month", length.out = 3) gives
  # "2016-01-31" "2016-03-02" "2016-03-31", NOT ...-02-29.... That is a
  # false-positive generator, not a gap detector, so it is avoided here.
  y0 <- as.integer(format(dates[1], "%Y"))
  m0 <- as.integer(format(dates[1], "%m"))
  months_since_start <- (m0 - 1L) + (seq_along(dates) - 1L)
  y_expected <- y0 + months_since_start %/% 12L
  m_expected <- (months_since_start %% 12L) + 1L
  expected <- sprintf("%04d-%02d", y_expected, m_expected)

  if (!identical(ym, expected)) {
    gap_at <- which(ym != expected)[1]
    stop(label, " are not contiguous monthly observations (first mismatch at position ",
         gap_at, ": got ", ym[gap_at], ", expected ", expected[gap_at], ").")
  }
  invisible(TRUE)
}

#' Stop unless every rebalance in a rebalance_audit data.frame solved
#' successfully.
#'
#' Explicitly guards against three ways this could otherwise silently pass
#' when it shouldn't: a missing `solver_status` column (`NULL != "OK"` is
#' `logical(0)`, so `any()` of it is FALSE), a zero-row audit, and any NA
#' status value (`NA != "OK"` is `NA`, not `TRUE`).
assert_all_rebalances_solved <- function(rebalance_audit) {
  if (is.null(rebalance_audit) || !("solver_status" %in% names(rebalance_audit))) {
    stop("rebalance_audit is missing a 'solver_status' column; cannot verify every rebalance solved.")
  }
  if (nrow(rebalance_audit) == 0) {
    stop("rebalance_audit has zero rows; the pipeline expects at least one rebalance.")
  }
  status <- rebalance_audit$solver_status
  if (anyNA(status)) {
    stop("rebalance_audit contains NA solver_status value(s); cannot verify every rebalance solved.")
  }
  bad <- status != "OK"
  if (any(bad)) {
    stop(sum(bad), " of ", nrow(rebalance_audit),
         " walk-forward rebalance(s) failed to solve. See rebalance-audit.csv for details.")
  }
  invisible(TRUE)
}

#' Stop unless `eval_dates` are present in `bench_R`'s index exactly --
#' same count, same dates, same order -- so a benchmark comparison is
#' never silently computed over a mismatched date range.
assert_benchmark_dates_match <- function(bench_R, eval_dates) {
  eval_dates <- as.Date(eval_dates)
  if (length(eval_dates) == 0) {
    stop("eval_dates is empty; the pipeline requires at least one evaluation date to check against the benchmark series.")
  }
  missing <- eval_dates[!eval_dates %in% index(bench_R)]
  if (length(missing) > 0) {
    stop("Benchmark series is missing ", length(missing),
         " date(s) required for the evaluation window: ",
         paste(format(missing), collapse = ", "))
  }
  aligned <- bench_R[eval_dates]
  if (nrow(aligned) != length(eval_dates) ||
      !identical(as.character(index(aligned)), as.character(eval_dates))) {
    stop("Benchmark dates do not exactly match the strategy evaluation dates after alignment.")
  }
  invisible(TRUE)
}

#' Stop if any value in a weights matrix/xts is NA, NaN, or infinite.
assert_finite_weights <- function(w, label = "weights") {
  vals <- as.numeric(coredata(w))
  if (length(vals) == 0) {
    stop("No weight values found in ", label, " (empty input); the pipeline requires at least one weight.")
  }
  if (!all(is.finite(vals))) {
    stop("Non-finite value(s) found in ", label, " (NA/NaN/Inf). Aborting.")
  }
  invisible(TRUE)
}
