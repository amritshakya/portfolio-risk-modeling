# Tests for R/plotting.R::plot_drawdowns() (Codex re-review, items 1 and 2).
#
# plot_drawdowns() returns (invisibly) a list(path, data) specifically so
# these tests can invoke the REAL production function and inspect the
# exact date/drawdown pairs it produced, rather than re-implementing its
# logic in a parallel test-only helper that could drift out of sync.

test_that("plot_drawdowns() does not error on an NA-containing series and aligns dates with values correctly", {
  # Regression test for the NA-length-mismatch bug: drawdown_series()
  # drops NA observations internally, so pairing its (shorter) output back
  # up with the original (unfiltered) date vector either errors or
  # silently misaligns dates and drawdown values.
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31", "2020-04-30", "2020-05-31"))
  r <- c(-0.10, NA, 0.05, -0.20, 0.10)
  R <- xts::xts(r, order.by = dates)

  out_path <- tempfile(fileext = ".png")
  on.exit(unlink(out_path), add = TRUE)

  result <- expect_no_error(plot_drawdowns(list(Series = R), out_path))
  expect_true(file.exists(out_path))

  # The NA observation (Feb) is dropped TOGETHER with its date, not just
  # its value -- so 4 of the 5 dates remain, and they are exactly the
  # non-NA dates, in order.
  expect_equal(nrow(result$data), 4)
  expect_equal(result$data$date, dates[!is.na(r)])

  # The drawdown values must match drawdown_series() applied to just the
  # non-NA returns (the same NA-omission convention used everywhere in
  # R/metrics.R), in the same order as the retained dates.
  expect_equal(result$data$drawdown, drawdown_series(r[!is.na(r)]), tolerance = 1e-12)
})

test_that("plot_drawdowns() reproduces the shared drawdown convention exactly (would fail if the chart's convention diverged from the metric's)", {
  # Smallest practical test that exercises plot_drawdowns() itself (not
  # just drawdown_series()) and would fail if plot_drawdowns() stopped
  # using drawdown_series() -- e.g. if it reverted to the pre-fix
  # cummax(cumprod(1+R)) formula, which returns 0 (not -10%) for the first
  # point below.
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31"))
  r <- c(-0.10, 0.05, -0.20)
  R <- xts::xts(r, order.by = dates)

  out_path <- tempfile(fileext = ".png")
  on.exit(unlink(out_path), add = TRUE)

  result <- plot_drawdowns(list(Series = R), out_path)

  expect_equal(as.numeric(result$data$drawdown), drawdown_series(r), tolerance = 1e-12)
  expect_equal(min(result$data$drawdown), max_drawdown(r), tolerance = 1e-12)

  # Explicitly rule out the pre-fix convention (which would plot 0 here).
  expect_equal(result$data$drawdown[1], -0.10, tolerance = 1e-10)
})

test_that("plot_drawdowns() output on complete (no-NA) data is unchanged: dates line up 1:1 with the input", {
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31", "2020-04-30"))
  r <- c(0.02, -0.05, 0.03, 0.01)
  R <- xts::xts(r, order.by = dates)

  out_path <- tempfile(fileext = ".png")
  on.exit(unlink(out_path), add = TRUE)

  result <- plot_drawdowns(list(Series = R), out_path)

  expect_equal(nrow(result$data), length(dates))
  expect_equal(result$data$date, dates)
  expect_equal(as.numeric(result$data$drawdown), drawdown_series(r), tolerance = 1e-12)
})
