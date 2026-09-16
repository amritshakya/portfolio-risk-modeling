# Test 1 (future-data invariance) and Test 2 (holding-period timing).
# These are the key anti-look-ahead tests for the whole project.

make_synthetic_returns <- function(Tn = 40, N = 3, seed = 42) {
  set.seed(seed)
  dates <- seq(as.Date("2016-01-31"), by = "month", length.out = Tn)
  R <- matrix(rnorm(Tn * N, mean = 0.01, sd = 0.05), nrow = Tn, ncol = N)
  colnames(R) <- paste0("A", 1:N)
  xts::xts(R, order.by = dates)
}

test_that("Test 1: changing a FUTURE return leaves earlier weights unchanged", {
  R <- make_synthetic_returns()
  est_window <- 12
  min_w <- rep(0, ncol(R))
  max_w <- rep(1, ncol(R))

  fit_before <- run_walk_forward_mvo(R, est_window = est_window, min_w = min_w, max_w = max_w)

  # Mutate a return that lies STRICTLY AFTER the estimation window used for
  # the earliest few signal dates (signal_idx starts at est_window = 12;
  # its estimation window is rows 1:12). Row 35 is far in the future
  # relative to that.
  R_mutated <- R
  R_mutated[35, 1] <- R_mutated[35, 1] + 5  # a large, obviously different shock

  fit_after <- run_walk_forward_mvo(R_mutated, est_window = est_window, min_w = min_w, max_w = max_w)

  # The first several signal dates' estimation windows (rows 1:12, 2:13, ...)
  # do not touch row 35 at all -> their target weights must be bit-for-bit
  # identical before and after the future mutation.
  unaffected_k <- 1:5  # signal_idx = 12..16, estimation windows end well before row 35
  w_before <- coredata(fit_before$target_weights)[unaffected_k, ]
  w_after <- coredata(fit_after$target_weights)[unaffected_k, ]

  expect_equal(w_before, w_after)

  # Sanity check the test is not vacuous: a LATER signal date whose
  # estimation window DOES include row 35 should actually change.
  # signal_idx = est_window - 1 + k (1-indexed k), so we need
  # estimation window (i-11):i to include row 35, e.g. i = 35 -> k = 35-11 = 24
  affected_k <- 24
  w_before_aff <- coredata(fit_before$target_weights)[affected_k, ]
  w_after_aff <- coredata(fit_after$target_weights)[affected_k, ]
  expect_false(isTRUE(all.equal(w_before_aff, w_after_aff)))
})

test_that("Test 2: a weight estimated through month t is applied ONLY to month t+1's return", {
  # Two assets, four months, with a DISTINCT return every month for every
  # asset (adversarial-review strengthening: with identical returns across
  # months, a same-period-vs-next-period bug can produce the numerically
  # "correct" value by coincidence and only be caught by a date-label
  # check. Distinct values make the correct row unambiguous on its own.)
  dates <- as.Date(c("2020-01-31", "2020-02-29", "2020-03-31", "2020-04-30"))
  R <- xts::xts(cbind(A = c(0.10, 0.20, 0.30, 0.40), B = c(-0.05, -0.15, -0.25, -0.35)),
                order.by = dates)

  target_weights <- xts::xts(
    rbind(c(A = 1, B = 0), c(A = 0, B = 1)),
    order.by = as.Date(c("2020-01-31", "2020-03-31"))
  )

  series <- compute_portfolio_series(R, target_weights, cost_rate = 0)

  # Row 1 of target_weights (100% A, dated Jan) must earn FEBRUARY's return
  # (A = 0.20) -- the row immediately AFTER Jan in R -- never January's own
  # return (A = 0.10).
  expect_equal(as.numeric(series$gross_return[1]), 0.20, tolerance = 1e-12)
  expect_equal(as.character(series$dates[1]), "2020-02-29")
  expect_false(isTRUE(all.equal(as.numeric(series$gross_return[1]), 0.10)))

  # Row 2 of target_weights (100% B, dated Mar) must earn APRIL's return
  # (B = -0.35), never March's own return (B = -0.25).
  expect_equal(as.numeric(series$gross_return[2]), -0.35, tolerance = 1e-12)
  expect_equal(as.character(series$dates[2]), "2020-04-30")
  expect_false(isTRUE(all.equal(as.numeric(series$gross_return[2]), -0.25)))
})

test_that("Boundary leakage test: mutating R[i+1] never changes the weight computed at signal i", {
  # The most surgical possible anti-look-ahead check: for a given signal
  # index i (estimation window ends at i), mutate ONLY the very next row
  # R[i+1] -- the exact return that weight_i is about to be scored on, and
  # therefore the single most dangerous possible off-by-one leak -- and
  # confirm weight_i is completely unaffected. Checked at the first, a
  # middle, and the last signal date, not just an early one, since a
  # leakage bug could plausibly only manifest once the estimation window
  # is no longer flush with the start of the series.
  R <- make_synthetic_returns(Tn = 40, N = 3, seed = 99)
  est_window <- 12
  min_w <- rep(0, ncol(R))
  max_w <- rep(1, ncol(R))

  fit_before <- run_walk_forward_mvo(R, est_window = est_window, min_w = min_w, max_w = max_w)

  signal_idx <- seq(est_window, nrow(R) - 1)  # mirrors run_walk_forward_mvo's own indexing
  boundary_i <- c(signal_idx[1], signal_idx[length(signal_idx) %/% 2], signal_idx[length(signal_idx)])

  for (i in boundary_i) {
    R_mutated <- R
    R_mutated[i + 1, 1] <- R_mutated[i + 1, 1] + 100  # an enormous, unmistakable shock

    fit_after <- run_walk_forward_mvo(R_mutated, est_window = est_window, min_w = min_w, max_w = max_w)

    k <- match(i, signal_idx)
    w_before <- as.numeric(fit_before$target_weights[k, ])
    w_after <- as.numeric(fit_after$target_weights[k, ])

    expect_equal(w_before, w_after,
                 info = paste0("Leakage detected: weight at signal index ", i,
                               " changed when R[", i + 1, "] was mutated"))
  }
})
