# R/plotting.R
#
# Minimal, functional figures only (per Stage 1 scope lock: no time spent
# on visual polish). Uses ggplot2, already a project dependency.
#
# NOTE: plot_drawdowns() below calls drawdown_series(), defined in
# R/metrics.R. That function is the single source of truth for the
# drawdown convention (wealth path starts at 1 before the first return),
# so the drawdown chart and the max_drawdown() metric can never disagree.
# The caller (scripts/run_stage1.R, or a test helper) is responsible for
# sourcing R/metrics.R before this file, for the same reason R/backtest.R
# does not self-source R/optimizer.R.

suppressMessages({
  library(ggplot2)
  library(xts)
  library(zoo)
})

#' Equity-curve chart (growth of $1) for a named list of monthly return xts
#' series, restricted to their common overlapping date range.
plot_equity_curves <- function(return_list, path, title = "Equity Curves (Growth of $1)") {
  common_dates <- Reduce(intersect, lapply(return_list, index))
  common_dates <- as.Date(common_dates)

  df_list <- lapply(names(return_list), function(nm) {
    r <- as.numeric(return_list[[nm]][common_dates])
    data.frame(date = common_dates, series = nm, wealth = cumprod(1 + r))
  })
  df <- do.call(rbind, df_list)

  p <- ggplot(df, aes(x = date, y = wealth, color = series)) +
    geom_line(linewidth = 0.7) +
    labs(title = title, x = NULL, y = "Wealth (Start = $1)", color = NULL) +
    theme_minimal()

  ggsave(path, p, width = 9, height = 5.5, dpi = 150)
  invisible(path)
}

#' Drawdown chart for the same named list of return series.
#'
#' Bug fixed here (Codex re-review): drawdown_series() -- like every other
#' metric in R/metrics.R -- drops NA observations internally (na.omit()),
#' which can make its output SHORTER than the `common_dates` vector it was
#' previously zipped back together with, silently misaligning dates and
#' drawdown values (or erroring, depending on recycling). Fix: drop NA
#' returns and their corresponding dates TOGETHER, per series, before
#' calling drawdown_series(), so its internal na.omit() is always a no-op
#' and its output length always matches the (possibly series-specific)
#' date vector it's paired with. This preserves the same
#' omit-NA-observations convention used everywhere else in R/metrics.R,
#' just applied consistently to dates as well as values.
#'
#' Returns (invisibly) a list with the written `path` and the underlying
#' plot `data` (date/series/drawdown), so the exact convention used to
#' produce the chart can be inspected and tested directly.
plot_drawdowns <- function(return_list, path, title = "Drawdowns (Monthly-Sampled)") {
  common_dates <- Reduce(intersect, lapply(return_list, index))
  common_dates <- as.Date(common_dates)

  df_list <- lapply(names(return_list), function(nm) {
    r <- as.numeric(return_list[[nm]][common_dates])
    keep <- !is.na(r)                # drop NA returns and their dates TOGETHER
    dates_i <- common_dates[keep]
    dd <- drawdown_series(r[keep])   # r[keep] has no NAs left, so length(dd) == length(dates_i) always
    data.frame(date = dates_i, series = nm, drawdown = dd)
  })
  df <- do.call(rbind, df_list)

  p <- ggplot(df, aes(x = date, y = drawdown, color = series)) +
    geom_line(linewidth = 0.7) +
    labs(title = title, x = NULL, y = "Drawdown", color = NULL) +
    theme_minimal()

  ggsave(path, p, width = 9, height = 5, dpi = 150)
  invisible(list(path = path, data = df))
}

#' Stacked-area chart of target (or realized) weights through time.
plot_weights_stacked <- function(weights_xts, path, title) {
  dates <- index(weights_xts)
  assets <- colnames(weights_xts)
  df <- data.frame(
    date = rep(dates, times = length(assets)),
    asset = rep(assets, each = length(dates)),
    weight = as.numeric(coredata(weights_xts))
  )

  p <- ggplot(df, aes(x = date, y = weight, fill = asset)) +
    geom_area(position = "stack") +
    labs(title = title, x = NULL, y = "Weight", fill = NULL) +
    theme_minimal()

  ggsave(path, p, width = 9, height = 5, dpi = 150)
  invisible(path)
}

#' Turnover bar chart (one-way turnover per rebalance).
plot_turnover <- function(one_way_turnover_xts, path, title = "One-Way Turnover per Rebalance") {
  df <- data.frame(date = index(one_way_turnover_xts), turnover = as.numeric(one_way_turnover_xts))

  p <- ggplot(df, aes(x = date, y = turnover)) +
    geom_col(fill = "steelblue") +
    labs(title = title, x = NULL, y = "One-Way Turnover") +
    theme_minimal()

  ggsave(path, p, width = 9, height = 4.5, dpi = 150)
  invisible(path)
}
