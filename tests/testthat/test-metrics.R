# Test 5: minimal hand-calculable checks on CAGR, Sharpe, and max drawdown
# to catch unit/annualization mistakes (not an exhaustive metrics suite).

test_that("Test 5: CAGR matches hand calculation", {
  # 12 months of a flat 1% monthly return.
  R <- rep(0.01, 12)
  expected <- (1.01)^12 - 1
  expect_equal(cagr(R), expected, tolerance = 1e-10)
})

test_that("Test 5: Sharpe ratio uses the documented monthly-excess-return formulation", {
  R <- c(0.02, -0.01, 0.03, 0.00, 0.01, -0.02)
  rf_annual <- 0.045
  rf_m <- (1 + rf_annual)^(1 / 12) - 1
  excess <- R - rf_m
  expected <- mean(excess) / sd(excess) * sqrt(12)
  expect_equal(sharpe_ratio(R, rf_annual), expected, tolerance = 1e-10)

  # The CAGR of R must NEVER appear in the Sharpe numerator (guard against
  # methodology-audit finding M3 recurring).
  bad_numerator <- cagr(R) - rf_annual
  expect_false(isTRUE(all.equal(sharpe_ratio(R, rf_annual), bad_numerator / (sd(R) * sqrt(12)))))
})

test_that("Test 5: max drawdown matches a hand-built example", {
  # Wealth path: 1 -> 1.10 -> 0.99 -> 1.05
  # Returns:        +10%    -10%     +6.0606...%
  R <- c(0.10, -0.10, 1.05 / 0.99 - 1)
  wealth <- cumprod(1 + R)
  expect_equal(wealth, c(1.10, 0.99, 1.05), tolerance = 1e-8)

  # Peak is 1.10 after month 1; trough is 0.99 after month 2.
  expected_mdd <- 0.99 / 1.10 - 1
  expect_equal(max_drawdown(R), expected_mdd, tolerance = 1e-10)
})

# --- Regression tests: drawdown must count a loss in the FIRST period as a
# drawdown against a starting wealth of 1, not just against itself.
# (Adversarial review finding: c(-0.10, 0.05) previously returned a max
# drawdown of 0 instead of -10%, because running_peak was seeded from
# cumprod(1+R)[1] -- i.e. from wealth AFTER the first loss -- rather than
# from the true starting wealth of 1.)

test_that("Test 5 (drawdown bug fix): a loss in the very first period is captured", {
  R <- c(-0.10, 0.05)
  expect_equal(max_drawdown(R), -0.10, tolerance = 1e-10)

  # Guard directly against the specific old bug: peak seeded from wealth[1]
  # (i.e. cummax(cumprod(1+R)) with NO floor at 1) would wrongly give 0.
  buggy_mdd <- min(cumprod(1 + R) / cummax(cumprod(1 + R)) - 1)
  expect_false(isTRUE(all.equal(max_drawdown(R), buggy_mdd)))
})

test_that("Test 5 (drawdown bug fix): a positive first return followed by a decline", {
  # Wealth: 1 -> 1.10 -> 0.88. Peak is 1.10 (reached AFTER period 1, not the
  # initial 1), trough is 0.88 -> drawdown = 0.88/1.10 - 1 = -20%.
  R <- c(0.10, -0.20)
  expect_equal(max_drawdown(R), 0.88 / 1.10 - 1, tolerance = 1e-10)
  expect_equal(max_drawdown(R), -0.20, tolerance = 1e-10)
})

test_that("Test 5 (drawdown bug fix): monotonic positive returns give exactly 0% drawdown", {
  R <- c(0.01, 0.02, 0.03, 0.005, 0.04)
  expect_equal(max_drawdown(R), 0, tolerance = 1e-12)
})

test_that("Test 5 (drawdown bug fix): metric and chart share one drawdown convention", {
  # R/plotting.R::plot_drawdowns() calls drawdown_series() directly, and
  # max_drawdown() is just min(drawdown_series()) -- assert that
  # relationship explicitly so the metric and the chart can never silently
  # diverge again.
  for (R in list(c(-0.10, 0.05), c(0.10, -0.20), c(0.01, 0.02, 0.03),
                  c(-0.05, -0.05, 0.20, -0.30, 0.10))) {
    expect_equal(max_drawdown(R), min(drawdown_series(R)), tolerance = 1e-12)
  }

  # The drawdown series itself must start from an implicit wealth of 1:
  # its first element reflects R[1] against that starting wealth, exactly
  # like max_drawdown() on a one-period series.
  R <- c(-0.10, 0.05)
  dd <- drawdown_series(R)
  expect_equal(dd[1], -0.10, tolerance = 1e-10)
})
