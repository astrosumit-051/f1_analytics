# 12_figures.R: every figure in the report, drawn with ggplot2 from the R results.
#
# R versions of report/figures/make_report_figures.py, figures/plot_windows.py,
# the plots in analysis/sensitivity/window_checks.py and models/simulation_figures.py.
# Each figure reads only result tables written by the earlier R steps, the saved
# locked results and (for the one-cycle replay) the raw lap times of one 2021 race.
# No outcome of 2024-2026 is read here: held-out panels use the saved scores.
#
# Writes PNGs to R/output/figures/.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
suppressPackageStartupMessages(library(ggplot2))

FIG_OUT <- file.path(R_OUT, "figures")
INK <- "#1f2328"; INK2 <- "#57606a"; MUTED <- "#8c959f"; GRIDC <- "#e5e7eb"
FINAL <- "#2a78d6"; BASE <- "#eb6834"; D1 <- "#1d5e85"; D23 <- "#a34229"
HELD <- "#2a78d6"; LOST <- "#eb6834"; BAR <- "#9db7d5"
ZONES <- c("#1c5cab", "#6da7ec", "#cde2fb")
GROUP_STYLE <- data.table(delay_group = c("d1", "d23", "same_lap", "leader_first"),
                          label = c("Undercut \u00b7 1 lap", "Undercut \u00b7 2\u20133 laps", "Same-lap stops", "Rival stopped first"),
                          colour = c(D1, D23, "#63518a", "#397653"), shape = c(16, 15, 17, 18))
pct <- function(x) paste0(round(100 * x), "%")

theme_report <- function(base = 10) {
  theme_minimal(base_size = base) +
    theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = GRIDC), axis.line = element_line(colour = MUTED, linewidth = 0.3),
          axis.text = element_text(colour = INK2), axis.title = element_text(colour = INK2),
          plot.title = element_text(colour = INK, size = base), plot.title.position = "plot",
          legend.position = "bottom", legend.title = element_blank(), legend.text = element_text(size = base - 2),
          plot.background = element_rect(fill = "white", colour = NA))
}

save_fig <- function(p, name, width, height) {
  dir.create(FIG_OUT, recursive = TRUE, showWarnings = FALSE)
  ggsave(file.path(FIG_OUT, name), p, width = width, height = height, dpi = 200, bg = "white")
  invisible(file.path(FIG_OUT, name))
}

rd <- function(...) fread(file.path(...), encoding = "UTF-8")

# ---------------------------------------------------------------- 1. the window (three panels)

fig_undercut_window <- function() {
  grid <- rd(R_OUT, "training_runs", "common_h3", "window_grid.csv")[model_id == "final_v1"]
  obs <- rd(R_OUT, "extensions", "observed_by_gap.csv")[completed > 0]
  obs <- merge(obs, GROUP_STYLE, by = "delay_group")
  nr <- rd(R_OUT, "extensions", "no_response_counts.csv")
  under <- obs[delay_group %in% c("d1", "d23")]
  lab_n <- obs[, .(n = sum(completed)), by = .(delay_group, label)][, legend := sprintf("%s (n=%d)", label, n)]
  obs <- merge(obs, lab_n[, .(delay_group, legend)], by = "delay_group")
  cols <- setNames(GROUP_STYLE$colour, GROUP_STYLE$delay_group)
  y_pct <- scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, 0.2), labels = pct)
  a <- ggplot() +
    geom_hline(yintercept = c(0.25, 0.5), colour = "#7b8490", linetype = "dotted", linewidth = 0.4) +
    geom_ribbon(data = grid, aes(gap_sec, ymin = p_lo, ymax = p_hi, fill = delay_group), alpha = 0.15) +
    geom_line(data = grid, aes(gap_sec, p_success, colour = delay_group), linewidth = 0.8) +
    geom_point(data = under, aes(mean_completed_gap_sec, observed_rate, colour = delay_group, shape = delay_group), size = 2) +
    scale_colour_manual(values = cols, labels = c(d1 = "Undercut \u00b7 1 lap", d23 = "Undercut \u00b7 2\u20133 laps")) +
    scale_fill_manual(values = cols, guide = "none") + scale_shape_manual(values = c(d1 = 16, d23 = 15), guide = "none") +
    scale_x_continuous(limits = c(0, 6), breaks = 0:6) + y_pct +
    labs(title = "Undercut window", x = "Starting gap (s)", y = "Stayed ahead at all four boundaries") + theme_report()
  b <- ggplot(obs, aes(mean_completed_gap_sec, observed_rate, colour = legend, shape = legend)) +
    geom_linerange(aes(ymin = p_lo, ymax = p_hi), alpha = 0.5, na.rm = TRUE) + geom_point(size = 2) +
    scale_colour_manual(values = setNames(cols[lab_n$delay_group], lab_n$legend)) +
    scale_shape_manual(values = setNames(GROUP_STYLE$shape[match(lab_n$delay_group, GROUP_STYLE$delay_group)], lab_n$legend)) +
    scale_x_continuous(limits = c(0, 6), breaks = 0:6) + y_pct +
    guides(colour = guide_legend(ncol = 2), shape = guide_legend(ncol = 2)) +
    labs(title = "Observed comparison groups", x = "Starting gap (s)", y = NULL) + theme_report()
  nr[, gap_band := factor(gap_band, levels = gap_band)]
  note <- "Counts only; same-cycle rate and denominator in text"
  c <- ggplot(nr, aes(gap_band, no_response_count)) + geom_col(fill = "#48736a", width = 0.8) +
    geom_text(aes(label = no_response_count), vjust = -0.4, size = 2.8, colour = INK2) +
    scale_y_continuous(expand = expansion(mult = c(0, 0.15))) +
    labs(title = "Rival no response", subtitle = note, x = "Starting gap band (s)", y = "Observed no-response records") +
    theme_report() + theme(plot.subtitle = element_text(colour = INK2, size = 8))
  # Base grid composition lets this standalone figure run without patchwork.
  panels <- lapply(seq_len(3), function(i) grid::grobTree(ggplotGrob(list(a, b, c)[[i]]),
    vp = grid::viewport(x = (i - 0.5) / 3, y = 0.46, width = 1 / 3, height = 0.89)))
  p <- do.call(grid::grobTree, c(panels, list(grid::textGrob(
    "F1 undercut window: 2018\u20132023 training races", x = 0.01, y = 0.99,
    just = c("left", "top"), gp = grid::gpar(fontsize = 13, col = INK)))))
  save_fig(p, "undercut_window.png", 15, 5.9)
}

# ---------------------------------------------------------------- 2. pit-wall zones

fig_window_zones <- function() {
  frozen <- rd(R_OUT, "frozen", "crossing_intervals.csv")[model_id == "final_v1" & outcome == "success_common_h3"]
  train <- rd(R_OUT, "training_runs", "common_h3", "crossing_intervals.csv")[model_id == "final_v1"]
  avg <- rd(R_OUT, "sensitivity", "averaged_crossings.csv")[outcome == "success_common_h3" & curve == "averaged"]
  rows <- data.table(delay_group = c("d23", "d1"), y = c(0, 1), label = c("Rival waits 2\u20133 laps", "Rival waits 1 lap"),
                     colour = c(D23, D1))
  zone_rgb <- t(col2rgb(ZONES)) / 255
  xs <- seq(0, 5, length.out = 600)
  # One colour strip per row: each zone fades into the next across its boundary's 95% range.
  strips <- lapply(seq_len(nrow(rows)), function(i) {
    f <- frozen[delay_group == rows$delay_group[i]]
    w <- function(thr) pmin(pmax((xs - f[threshold == thr, lo_sec]) / (f[threshold == thr, hi_sec] - f[threshold == thr, lo_sec]), 0), 1)
    t50 <- w(0.5); t25 <- w(0.25)
    rgbm <- ((outer(1 - t50, zone_rgb[1, ]) + outer(t50, zone_rgb[2, ])) * (1 - t25)) + outer(t25, zone_rgb[3, ])
    annotation_raster(matrix(rgb(rgbm[, 1], rgbm[, 2], rgbm[, 3]), nrow = 1), xmin = 0, xmax = 5,
                      ymin = rows$y[i] - 0.23, ymax = rows$y[i] + 0.23, interpolate = TRUE)
  })
  marks <- merge(frozen, rows, by = "delay_group")[, yy := y + ifelse(threshold == 0.5, 0.33, 0.47)]
  tr <- merge(train, rows, by = "delay_group"); av <- merge(avg, rows, by = "delay_group")
  key <- data.table(x = 0, y = 0, k = factor(c("Better than even (> 50%)", "Marginal (25\u201350%)", "Long shot (< 25%)"),
                                             levels = c("Better than even (> 50%)", "Marginal (25\u201350%)", "Long shot (< 25%)")))
  p <- ggplot() +
    strips +
    geom_point(data = key, aes(x, y, colour = k), alpha = 0, shape = 15) +
    scale_colour_manual(values = setNames(ZONES, levels(key$k)), guide = guide_legend(override.aes = list(alpha = 1, size = 5))) +
    geom_errorbarh(data = marks, aes(y = yy, xmin = lo_sec, xmax = hi_sec), height = 0.06, colour = INK, linewidth = 0.5) +
    geom_point(data = marks, aes(crossing_gap_sec, yy), colour = INK, size = 1.6) +
    geom_text(data = marks, aes(hi_sec + 0.06, yy, label = sprintf("%s: %.2f s", pct(threshold), crossing_gap_sec)),
              hjust = 0, size = 2.9, colour = INK) +
    geom_point(data = tr, aes(crossing_gap_sec, y - 0.33), shape = 25, fill = "white", colour = INK2, size = 2) +
    geom_point(data = av, aes(crossing_gap_sec, y - 0.33), shape = 23, fill = INK2, colour = "white", size = 2) +
    scale_y_continuous(breaks = rows$y, labels = rows$label, limits = c(-0.6, 1.75)) +
    scale_x_continuous(limits = c(0, 5), expand = c(0, 0)) + coord_cartesian(clip = "off") +
    labs(x = "Gap to the car ahead when the undercut starts (s)", y = NULL,
         caption = "Bars: frozen 2018\u20132024 crossing with its 95% range.  \u25bd 2018\u20132023 fit at medians.  \u25c6 2018\u20132023 fit averaged over real pairs.") +
    theme_report() + theme(axis.text.y = element_text(colour = rows$colour, face = "bold", size = 9.5),
                           plot.margin = margin(5, 60, 5, 5),
                           panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC),
                           legend.position = "top", plot.caption = element_text(colour = MUTED, size = 7.5, hjust = 0))
  save_fig(p, "window_zones.png", 7.6, 3.6)
}

# ---------------------------------------------------------------- 3-5. held-out seasons

held_out <- function() {
  tune <- rd(R_OUT, "tuning", "tune_metrics.csv")
  t <- tune[model_id %in% c("primary_combined_v1", "baseline_gap_v1")]
  t[, model_id := fifelse(model_id == "primary_combined_v1", "final_v1", model_id)]
  rbind(t[, .(season = "2024 selection", outcome = "success_h3", model_id, pairs = scored_pairs, races = scored_races,
              log_loss, mean_prediction, observed_rate)],
        rd(R_OUT, "locked", "heldout_scores.csv")[, .(season = fifelse(split == "test", "2025 locked test", "2026 transfer"),
              outcome, model_id, pairs = scored_pairs, races = scored_races, log_loss, mean_prediction, observed_rate)])
}

SEASON_ORDER <- c("2024 selection", "2025 locked test", "2026 transfer")

fig_scoreboard <- function() {
  h <- held_out()
  d <- dcast(h, season + outcome ~ model_id, value.var = "log_loss")[, diff := final_v1 - baseline_gap_v1]
  iv <- rd(R_OUT, "locked", "heldout_scores.csv")[model_id == "final_v1",
          .(season = fifelse(split == "test", "2025 locked test", "2026 transfer"), outcome, lo = ll_diff_lo, hi = ll_diff_hi)]
  d <- merge(d, iv, by = c("season", "outcome"), all.x = TRUE)
  d <- merge(d, h[model_id == "final_v1", .(season, outcome, pairs, races)], by = c("season", "outcome"))
  d[, y := (3 - match(season, SEASON_ORDER)) + ifelse(outcome == "success_h3", 0.12, -0.12)]
  d[, kind := fifelse(is.na(lo), "2024: chosen on this season, no interval",
                      fifelse(outcome == "success_h3", "Three laps after the stop", "Common lap"))]
  p <- ggplot(d, aes(diff, y)) + geom_vline(xintercept = 0, colour = INK) +
    geom_errorbarh(aes(xmin = lo, xmax = hi), height = 0, colour = FINAL, linewidth = 0.8, na.rm = TRUE) +
    geom_point(aes(shape = kind), colour = FINAL, fill = "white", size = 2.6, stroke = 1.1) +
    scale_shape_manual(values = c("Three laps after the stop" = 16, "Common lap" = 15, "2024: chosen on this season, no interval" = 21)) +
    geom_text(aes(x = 0.26, label = sprintf("%+.3f   %d pairs, %d races", diff, pairs, races)), hjust = 0, size = 2.8, colour = INK2) +
    annotate("text", x = -0.195, y = 2.55, label = "\u2190 final model better", hjust = 0, size = 2.8, colour = INK2) +
    annotate("text", x = 0.245, y = 2.55, label = "gap-only better \u2192", hjust = 1, size = 2.8, colour = INK2) +
    scale_y_continuous(breaks = 2:0, labels = SEASON_ORDER, limits = c(-0.6, 2.6)) +
    coord_cartesian(xlim = c(-0.2, 0.25), clip = "off") +
    labs(x = "Log loss, final model minus gap-only curve", y = NULL) + theme_report() +
    theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC),
          axis.text.y = element_text(colour = INK), legend.position = "top", plot.margin = margin(5, 150, 5, 5))
  save_fig(p, "heldout_scoreboard.png", 7.6, 3.6)
}

fig_predicted_vs_observed <- function() {
  h <- held_out()[outcome == "success_h3"]
  h[, y := 3 - match(season, SEASON_ORDER)]
  obs <- unique(h[, .(season, y, observed_rate, pairs)])
  # Put the "observed" label on the side with no connector lines, as in the Python figure.
  obs[, left := vapply(season, function(s) min(h[season == s, mean_prediction]) >= observed_rate[1], logical(1)), by = season]
  pr <- h[, .(season, y = y + ifelse(model_id == "final_v1", 0.2, -0.2), y0 = y, model_id, p = mean_prediction)]
  pr <- merge(pr, obs[, .(season, observed_rate)], by = "season")
  pr[, who := fifelse(model_id == "final_v1", "Final model, mean prediction", "Gap-only curve, mean prediction")]
  p <- ggplot() +
    geom_segment(data = pr, aes(x = 100 * observed_rate, xend = 100 * p, y = y0, yend = y, colour = who), alpha = 0.6) +
    geom_point(data = pr, aes(100 * p, y, colour = who), size = 3) +
    geom_text(data = pr, aes(100 * p + ifelse(p >= observed_rate, 0.3, -0.3), y, label = sprintf("%.1f%%", 100 * p),
                             hjust = ifelse(p >= observed_rate, 0, 1)), size = 2.7, colour = INK2) +
    geom_point(data = obs, aes(100 * observed_rate, y, shape = "Observed"), colour = INK, size = 2.8) +
    geom_text(data = obs, aes(100 * observed_rate + ifelse(left, -0.35, 0.35), y, hjust = ifelse(left, 1, 0),
                              label = sprintf("observed %.1f%%", 100 * observed_rate)), size = 2.8, colour = INK) +
    geom_text(data = obs, aes(27.6, y, label = sprintf("%d pairs", pairs)), hjust = 0, size = 2.8, colour = MUTED) +
    scale_colour_manual(values = c("Final model, mean prediction" = FINAL, "Gap-only curve, mean prediction" = BASE)) +
    scale_shape_manual(values = c(Observed = 18)) +
    scale_y_continuous(breaks = 2:0, labels = SEASON_ORDER, limits = c(-0.6, 2.6)) + xlim(12.5, 29.5) +
    labs(x = "Share of undercuts that kept the place, three laps after the stop (%)", y = NULL) + theme_report() +
    theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC), legend.position = "top")
  save_fig(p, "predicted_vs_observed.png", 7.2, 3.3)
}

wilson <- function(s, n, z = 1.96) {
  p <- s / n; centre <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  list(lo = centre - half, hi = centre + half)
}

fig_calibration <- function() {
  c <- rbindlist(lapply(c("test", "transfer"), function(s)
    fread(file.path(ROOT, "evaluation", "locked_results", s, "calibration.csv"))[, season := fifelse(s == "test", "2025 locked test", "2026 transfer")]))
  c <- c[outcome == "success_h3"]
  c[, successes := round(n * observed_rate)]
  w <- wilson(c$successes, c$n); c[, `:=`(lo = w$lo, hi = w$hi)]
  c[, who := fifelse(model_id == "final_v1", "Final model", "Gap-only curve")]
  p <- ggplot(c, aes(mean_prediction, observed_rate, colour = who)) +
    geom_abline(slope = 1, intercept = 0, colour = MUTED, linetype = "dotted") +
    geom_linerange(aes(ymin = lo, ymax = hi), alpha = 0.45, linewidth = 0.8) +
    geom_point(aes(size = n, fill = who), shape = 21, colour = "white", stroke = 0.6, alpha = 0.9) +
    # Each count sits just beyond its marker's edge, so it clears markers of any size.
    geom_text(aes(x = mean_prediction + 0.03 + 0.007 * sqrt(n), y = observed_rate + 0.025 + 0.005 * sqrt(n), label = n),
              size = 2.5, hjust = 0, show.legend = FALSE) +
    facet_wrap(~season) + scale_colour_manual(values = c("Final model" = FINAL, "Gap-only curve" = BASE), aesthetics = c("colour", "fill")) +
    scale_size_area(max_size = 7, guide = "none") + coord_equal(xlim = c(0, 1), ylim = c(0, 1)) +
    labs(x = "Mean predicted probability", y = "Observed share",
         caption = "Three-lap outcome; saved bin counts. Pair-level Wilson bars ignore shared races;\nthese are descriptive, not race-aware calibration tests.") +
    theme_report() + theme(panel.grid.major.x = element_line(colour = GRIDC), plot.caption = element_text(colour = MUTED, hjust = 0.5, size = 7.5),
                           strip.text = element_text(hjust = 0, colour = INK))
  save_fig(p, "calibration_2025_2026.png", 7.4, 3.9)
}

# ---------------------------------------------------------------- 6-7. sensitivity

GROUP_NAMES <- c(d1 = "Rival waits 1 lap", d23 = "Rival waits 2\u20133 laps")

fig_averaged_window <- function() {
  w <- rd(R_OUT, "sensitivity", "averaged_window.csv")[outcome == "success_common_h3"]
  w[, panel := factor(GROUP_NAMES[delay_group], levels = GROUP_NAMES)]
  long <- rbind(w[, .(panel, delay_group, gap_sec, p = p_averaged, curve = "Averaged over real training pairs")],
                w[, .(panel, delay_group, gap_sec, p = p_medians, curve = "Training medians (no car between)")])
  p <- ggplot() + geom_hline(yintercept = c(0.25, 0.5), colour = MUTED, linetype = "dotted", linewidth = 0.4) +
    geom_ribbon(data = w, aes(gap_sec, ymin = p_averaged_lo, ymax = p_averaged_hi, fill = delay_group), alpha = 0.15) +
    geom_line(data = long, aes(gap_sec, p, colour = delay_group, linetype = curve), linewidth = 0.8) +
    facet_wrap(~panel) + scale_colour_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_fill_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_linetype_manual(values = c("Averaged over real training pairs" = "solid", "Training medians (no car between)" = "dashed")) +
    scale_x_continuous(limits = c(0, 6)) + scale_y_continuous(limits = c(0, 1)) +
    labs(x = "Starting gap (s)", y = "Chance of keeping the place, common lap") + theme_report() +
    theme(strip.text = element_text(hjust = 0, colour = INK))
  save_fig(p, "averaged_window.png", 9, 3.8)
}

fig_horizon_window <- function() {
  h <- rd(R_OUT, "sensitivity", "horizon_window.csv")
  h[, panel := factor(GROUP_NAMES[delay_group], levels = GROUP_NAMES)]
  labs3 <- c(success_h0 = "0 laps (later out-lap)", success_h3 = "3 laps (primary)", success_h5 = "5 laps")
  h[, horizon := factor(labs3[outcome], levels = labs3)]
  p <- ggplot(h, aes(gap_sec, p_medians, colour = delay_group, linetype = horizon)) +
    geom_hline(yintercept = c(0.25, 0.5), colour = MUTED, linetype = "dotted", linewidth = 0.4) +
    geom_line(linewidth = 0.8) + facet_wrap(~panel) +
    scale_colour_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_linetype_manual(values = c("dotted", "solid", "dashed"), name = "Ahead through") +
    scale_x_continuous(limits = c(0, 6)) + scale_y_continuous(limits = c(0, 1)) +
    labs(x = "Starting gap (s)", y = "Chance of keeping the place") + theme_report() +
    theme(strip.text = element_text(hjust = 0, colour = INK), legend.title = element_text(size = 8))
  save_fig(p, "horizon_window.png", 9, 3.8)
}

# ---------------------------------------------------------------- 8-9. simulation

fig_monte_carlo <- function(mc, grid) {
  suppressPackageStartupMessages(library(patchwork))
  panels <- lapply(names(mc), function(g) {
    r <- mc[[g]]; n <- length(r$y)
    held <- sort(r$y, decreasing = TRUE)
    dots <- data.table(x = rep(0:24, length.out = n), y = rep(19:0, each = 25)[seq_len(n)],
                       what = ifelse(held, "Undercut held, three laps after the common lap", "Rival kept the place"))
    ref <- grid[delay_group == "d1" & gap_sec == as.numeric(g) & extra_pit_sec == 0, success_rate]
    d <- ggplot(dots, aes(x, y, colour = what)) + geom_point(size = 1.4) + coord_equal() +
      scale_colour_manual(values = c("Undercut held, three laps after the common lap" = HELD, "Rival kept the place" = LOST)) +
      labs(title = sprintf("%.0f s gap: held in %d of %d (%s)", as.numeric(g), sum(r$y), n, pct(mean(r$y))),
           subtitle = sprintf("4,000-cycle run in scenario_grid.csv: %s", pct(ref))) +
      theme_void(base_size = 9) + theme(legend.position = "bottom", legend.title = element_blank(),
                                        plot.title = element_text(colour = INK, size = 10), plot.subtitle = element_text(colour = MUTED, size = 8))
    hst <- ggplot(data.table(p = 100 * r$p), aes(p)) + geom_histogram(breaks = seq(0, 100, 5), fill = BAR, colour = "white") +
      geom_vline(xintercept = 100 * mean(r$p), colour = INK, linetype = "dashed") +
      annotate("text", x = 100 * mean(r$p), y = Inf, label = sprintf("mean %s", pct(mean(r$p))), vjust = 1.2, hjust = -0.1, size = 3) +
      scale_x_continuous(limits = c(0, 100), breaks = seq(0, 100, 25), labels = function(x) paste0(x, "%")) +
      labs(x = if (g == tail(names(mc), 1)) "Chance the undercut holds" else NULL, y = NULL,
           title = if (g == names(mc)[1]) sprintf("Predicted chance across the %d cycles", n) else NULL) +
      theme_report(9) + theme(axis.text.y = element_blank(), panel.grid.major.y = element_blank())
    d | hst
  })
  p <- wrap_plots(panels, ncol = 1) + plot_layout(guides = "collect") & theme(legend.position = "bottom")
  save_fig(p, "report_monte_carlo_500.png", 8.2, 5.8)
}

fig_replay <- function(lead, rec, p_before) {
  codes <- c(max_verstappen = "VER", hamilton = "HAM")
  cc <- codes[[rec$chaser]]; ll <- codes[[rec$leader]]
  lo <- rec$ref_lap - 4; hi <- rec$common_lap + 4
  g <- lead[lap >= lo & lap <= hi]
  check <- rec$common_lap:(rec$common_lap + 3)
  g[, inside := lap %in% check]
  verdict <- if (all(g[inside == TRUE]$lead_sec > 0)) "yes, the undercut held" else "no"
  first <- g[lap == rec$ref_lap]$lead_sec; after <- g[lap == rec$comparison_lap]$lead_sec
  p <- ggplot(g, aes(lap, lead_sec)) +
    annotate("rect", xmin = min(check) - 0.4, xmax = max(check) + 0.4, ymin = -Inf, ymax = Inf, fill = "#dbe8f7") +
    geom_hline(yintercept = 0, colour = INK, linewidth = 0.4) + geom_line(colour = MUTED) +
    geom_point(aes(colour = inside, size = inside)) + scale_colour_manual(values = c(`FALSE` = INK2, `TRUE` = HELD), guide = "none") +
    scale_size_manual(values = c(`FALSE` = 1.6, `TRUE` = 2.3), guide = "none") +
    geom_vline(xintercept = c(rec$chaser_stop_lap, rec$leader_stop_lap) + 0.5, colour = MUTED, linetype = "dotted") +
    annotate("text", x = rec$chaser_stop_lap + 0.4, y = -21.5, label = sprintf("%s stops\n(in-lap %d)", cc, rec$chaser_stop_lap),
             hjust = 1, vjust = 0, size = 2.9, colour = INK2) +
    annotate("text", x = rec$leader_stop_lap + 0.6, y = -21.5, label = sprintf("%s stops\n(in-lap %d)", ll, rec$leader_stop_lap),
             hjust = 0, vjust = 0, size = 2.9, colour = INK2) +
    annotate("text", x = min(check) - 0.3, y = -6, label = sprintf("Check from the common lap\n(%d) to lap %d:\nahead at every lap end?\n%s",
             min(check), max(check), verdict), hjust = 0, vjust = 1, size = 2.9, colour = INK2) +
    annotate("text", x = rec$ref_lap - 0.2, y = first + 1.5, label = sprintf("%s %.1f s behind %s\nbefore the stops", cc, abs(first), ll),
             hjust = 1, vjust = 0, size = 2.9, colour = INK) +
    annotate("text", x = rec$comparison_lap + 0.2, y = after + 1.5, label = sprintf("%s %.1f s ahead\nafter both stops", cc, after),
             hjust = 0, vjust = 0, size = 2.9, colour = INK) +
    scale_x_continuous(breaks = lo:hi, limits = c(lo - 0.5, hi + 0.5)) + coord_cartesian(ylim = c(-22, 13)) +
    labs(x = "Lap", y = sprintf("%s's lead over %s (s)", cc, ll),
         title = sprintf("%d United States Grand Prix: %s stops first, %s waits %d laps. Model chance before the stop: %s",
                         rec$year, cc, ll, rec$delay, pct(p_before))) + theme_report(9)
  save_fig(p, "report_replay_cycle.png", 8.2, 3.9)
}

run_figures <- function(raw = NULL) {
  fig_undercut_window(); fig_window_zones(); fig_scoreboard(); fig_predicted_vs_observed(); fig_calibration()
  fig_averaged_window(); fig_horizon_window()
  source(file.path(ROOT, "R", "11_simulate.R"))
  train <- sim_training(read_pairs()); m <- sim_model(train)
  fig_monte_carlo(monte_carlo_500(m, train), rd(R_OUT, "simulation", "scenario_grid.csv"))
  if (!is.null(raw)) {
    rec <- train[battle_id == REPORT_REPLAY]
    fig_replay(recorded_lead(raw, rec), rec, predict_model(m, rec))
  }
  msg("figures written to %s", FIG_OUT)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  run_figures(if (length(args)) args[1] else NULL)
}
