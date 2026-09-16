# Focused tests for the lightweight pipeline correctness gates in
# R/guards.R (Codex re-review, item 3). Each guard is tested for both its
# intended pass case and its intended failure case, including the
# malformed-input cases the review specifically flagged (empty date
# sequences, a missing solver_status column) that previously passed
# silently instead of failing.

## assert_contiguous_monthly() -----------------------------------------------

test_that("assert_contiguous_monthly() passes valid contiguous month-ends, including a leap-year Feb", {
  dates <- as.Date(c("2019-12-31", "2020-01-31", "2020-02-29", "2020-03-31"))
  expect_true(assert_contiguous_monthly(dates))
})

test_that("assert_contiguous_monthly() passes a December-to-January year transition", {
  dates <- as.Date(c("2021-11-30", "2021-12-31", "2022-01-31", "2022-02-28"))
  expect_true(assert_contiguous_monthly(dates))
})

test_that("assert_contiguous_monthly() rejects a missing (skipped) month", {
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-04-30"))  # March skipped
  expect_error(assert_contiguous_monthly(dates), "not contiguous")
})

test_that("assert_contiguous_monthly() rejects duplicate month labels", {
  dates <- as.Date(c("2020-01-31", "2020-01-31", "2020-02-29"))
  expect_error(assert_contiguous_monthly(dates), "not contiguous")
})

test_that("assert_contiguous_monthly() rejects reversed (out-of-order) months", {
  dates <- as.Date(c("2020-02-29", "2020-01-31", "2020-03-31"))
  expect_error(assert_contiguous_monthly(dates), "not contiguous")
})

test_that("assert_contiguous_monthly() does not silently pass an empty date vector", {
  expect_error(assert_contiguous_monthly(as.Date(character(0))), "empty")
})

test_that("assert_contiguous_monthly() accepts a single date trivially", {
  expect_true(assert_contiguous_monthly(as.Date("2020-01-31")))
})

## assert_all_rebalances_solved() --------------------------------------------

test_that("assert_all_rebalances_solved() rejects any non-OK solver status", {
  audit <- data.frame(solver_status = c("OK", "OK", "FAILED: singular matrix"))
  expect_error(assert_all_rebalances_solved(audit), "failed to solve")
})

test_that("assert_all_rebalances_solved() passes when every status is OK", {
  audit <- data.frame(solver_status = c("OK", "OK", "OK"))
  expect_true(assert_all_rebalances_solved(audit))
})

test_that("assert_all_rebalances_solved() fails (rather than silently passing) when solver_status is missing entirely", {
  # Regression guard: rebalance_audit$solver_status on a data.frame with no
  # such column is NULL; NULL != "OK" is logical(0); any(logical(0)) is
  # FALSE -- so a naive implementation silently passes here.
  audit <- data.frame(estimation_end = as.Date(c("2020-01-31", "2020-02-29")))
  expect_error(assert_all_rebalances_solved(audit), "solver_status")
})

test_that("assert_all_rebalances_solved() fails on NA solver_status rather than silently passing", {
  audit <- data.frame(solver_status = c("OK", NA_character_, "OK"))
  expect_error(assert_all_rebalances_solved(audit))
})

test_that("assert_all_rebalances_solved() fails (rather than silently passing) on a zero-row audit", {
  audit <- data.frame(solver_status = character(0))
  expect_error(assert_all_rebalances_solved(audit), "zero rows")
})

## assert_finite_weights() ---------------------------------------------------

test_that("assert_finite_weights() rejects NA/NaN/Inf weights", {
  expect_error(assert_finite_weights(c(0.5, NA, 0.5)), "Non-finite")
  expect_error(assert_finite_weights(c(0.5, NaN, 0.5)), "Non-finite")
  expect_error(assert_finite_weights(c(0.5, Inf, -0.5)), "Non-finite")
})

test_that("assert_finite_weights() passes ordinary finite weights", {
  expect_true(assert_finite_weights(c(0.2, 0.2, 0.2, 0.2, 0.2)))
})

test_that("assert_finite_weights() does not silently pass an empty weight vector", {
  expect_error(assert_finite_weights(numeric(0)), "empty")
})

## assert_benchmark_dates_match() --------------------------------------------

test_that("assert_benchmark_dates_match() rejects a missing evaluation date", {
  bench_dates <- as.Date(c("2020-01-31", "2020-02-29"))
  bench_R <- xts::xts(c(0.01, 0.02), order.by = bench_dates)
  eval_dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31"))  # March missing from bench_R
  expect_error(assert_benchmark_dates_match(bench_R, eval_dates), "missing")
})

test_that("assert_benchmark_dates_match() rejects a mismatched (misaligned) benchmark date set", {
  bench_dates <- as.Date(c("2020-01-31", "2020-03-31"))  # Feb replaced by an unrelated date
  bench_R <- xts::xts(c(0.01, 0.02), order.by = bench_dates)
  eval_dates <- as.Date(c("2020-01-31", "2020-02-29"))
  expect_error(assert_benchmark_dates_match(bench_R, eval_dates))
})

test_that("assert_benchmark_dates_match() passes when dates align exactly", {
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31"))
  bench_R <- xts::xts(c(0.01, -0.02, 0.03), order.by = dates)
  expect_true(assert_benchmark_dates_match(bench_R, dates))
})

test_that("assert_benchmark_dates_match() does not silently pass an empty eval_dates vector", {
  bench_R <- xts::xts(c(0.01, 0.02), order.by = as.Date(c("2020-01-31", "2020-02-29")))
  expect_error(assert_benchmark_dates_match(bench_R, as.Date(character(0))), "empty")
})
