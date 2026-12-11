# visuals.R: everything the undercut dashboard draws (issue #85): the look (colours,
# fonts, CSS), every chart and every card of the three tabs. R/dashboard/app.R loads this
# file and supplies the data; nothing here reads a file, fits a model or scores a season.
# Each function takes the values it shows and returns a ggplot or Shiny tags.
#
# Until #85 these pieces were inside R/dashboard/app.R and R/dashboard/pitwall_tab.R;
# the code and the look are unchanged.

# ------------------------------------------------------------------------------ look
INK <- "#18181b"; MUTED <- "#71717a"; LINE <- "#e4e4e7"; GRIDC <- "#ececef"
BLUE <- "#2563eb"; ORANGE <- "#ea580c"; RED <- "#e10600"
GROUP_COLOUR <- c(d1 = BLUE, d23 = ORANGE)
GROUP_LABEL <- c(d1 = "Rival pits next lap", d23 = "Rival pits 2-3 laps later")

pct <- function(p, digits = 0) ifelse(is.na(p), "n/a", paste0(formatC(100 * p, format = "f", digits = digits), "%"))
pct1 <- function(p) pct(p, 1)
pts <- function(x) sprintf("%+.1f pts", 100 * x)

THEME <- bs_theme(version = 5, bg = "#f7f7f8", fg = INK, primary = INK, secondary = MUTED,
                  base_font = font_collection("Inter", "system-ui", "-apple-system", "Segoe UI", "Roboto", "Helvetica", "Arial", "sans-serif"),
                  font_scale = 1.05, "border-radius" = "12px", "card-border-color" = LINE)

STYLE <- "
:root { --ink:#18181b; --muted:#71717a; --faint:#a1a1aa; --line:#e4e4e7; --soft:#f1f1f3; --blue:#2563eb; --orange:#ea580c; --red:#e10600;
        --good:#15803d; --warn:#b45309; --bad:#b91c1c; --good-bg:#dcfce7; --warn-bg:#fef3c7; --bad-bg:#fee2e2; }
body { -webkit-font-smoothing: antialiased; }
.navbar { background:#fff !important; border-bottom:1px solid var(--line); padding-top:0; padding-bottom:0; min-height:58px; }
.navbar-brand { font-weight:800; letter-spacing:-0.01em; display:flex; align-items:center; gap:10px; }
.navbar-brand .mark { width:9px; height:22px; background:var(--red); border-radius:2px; display:inline-block; }
.navbar .nav-link { color:var(--muted) !important; font-weight:600; padding:18px 14px !important; border-bottom:3px solid transparent; }
.navbar .nav-link.active { color:var(--ink) !important; border-bottom-color:var(--red); }
.fit-chip { font-size:13px; color:var(--muted); border:1px solid var(--line); border-radius:999px; padding:4px 12px; cursor:help; white-space:nowrap; }
.tab-content > .tab-pane { padding: 22px 26px 30px; max-width: 1500px; margin: 0 auto; }
.card { --bs-card-bg:#fff; background:#fff; border:1px solid var(--line); box-shadow:none; border-radius:14px; }
.card-body { padding:20px 22px; }
.label { font-size:12.5px; font-weight:600; color:var(--muted); text-transform:uppercase; letter-spacing:.05em; }
h2.title { font-size:26px; font-weight:800; letter-spacing:-0.02em; margin:0; }
.subtitle { color:var(--muted); margin:2px 0 0; }
/* controls */
.ctl { margin-bottom:18px; }
.ctl-head { display:flex; justify-content:space-between; align-items:baseline; }
.ctl-name { font-weight:600; }
.ctl-val { font-weight:700; font-variant-numeric:tabular-nums; }
.ctl .form-group { margin:0; }
.ctl-ends { display:flex; justify-content:space-between; font-size:12px; color:var(--faint); margin-top:2px; }
.irs--shiny { height:30px; }
.irs--shiny .irs-single, .irs--shiny .irs-min, .irs--shiny .irs-max, .irs--shiny .irs-grid, .irs--shiny .irs-from, .irs--shiny .irs-to { display:none !important; }
.irs--shiny .irs-line { top:12px !important; height:6px !important; background:#e4e4e7 !important; border:none !important; border-radius:3px; }
.irs--shiny .irs-bar { top:12px !important; height:6px !important; background:var(--ink) !important; border:none !important; border-radius:3px; }
.irs--shiny .irs-handle { top:5px !important; width:20px !important; height:20px !important; border:2px solid var(--ink) !important; background:#fff !important; box-shadow:0 1px 3px rgba(0,0,0,.2) !important; }
.seg .form-group { margin:6px 0 0; }
.seg .shiny-options-group { display:flex; background:var(--soft); border-radius:10px; padding:3px; }
.seg .form-check, .seg label.radio-inline { flex:1; margin:0 !important; padding:0 !important; }
.seg input[type=radio] { position:absolute; opacity:0; }
.seg label span, .seg .form-check-label { display:block; text-align:center; padding:6px 10px; border-radius:8px; cursor:pointer; color:var(--muted); font-weight:500; }
.seg input:checked + span, .seg input:checked + label { background:#fff; color:var(--ink); font-weight:600; box-shadow:0 1px 2px rgba(0,0,0,.12); }
.seg.inline .shiny-options-group { display:inline-flex; }
.seg.inline .form-check, .seg.inline label.radio-inline { flex:none; }
details.more { border-top:1px solid var(--line); padding-top:14px; margin-top:4px; }
details.more > summary { cursor:pointer; font-weight:600; list-style:none; display:flex; justify-content:space-between; align-items:center; }
details.more > summary::-webkit-details-marker { display:none; }
details.more > summary::after { content:'+'; color:var(--muted); font-size:20px; font-weight:400; }
details.more[open] > summary::after { content:'\\2212'; }
details.more[open] > summary { margin-bottom:12px; }
details.more .hint { font-size:13px; color:var(--muted); margin:-4px 0 14px; }
.weak { font-size:10.5px; font-weight:600; text-transform:uppercase; letter-spacing:.04em; color:var(--muted);
        background:var(--soft); border-radius:999px; padding:1px 7px; margin-left:6px; vertical-align:2px; }
.btn-reset { width:100%; border-radius:10px; border:1px solid var(--line); background:#fff; font-weight:600; padding:7px; }
/* hero */
.eyebrow { color:var(--muted); }
.big { font-size:96px; font-weight:800; line-height:1; letter-spacing:-0.045em; margin:6px 0 4px; font-variant-numeric:tabular-nums; }
.big.unsupported { opacity:.35; }
.big-sub { color:var(--muted); font-size:17px; }
.chips { display:flex; gap:8px; flex-wrap:wrap; margin-top:14px; min-height:4px; }
.chip { display:inline-block; font-size:13px; font-weight:600; padding:3px 11px; border-radius:999px; cursor:help; }
.chip.warn { background:var(--warn-bg); color:var(--warn); } .chip.bad { background:var(--bad-bg); color:var(--bad); }
.chip.flat { background:var(--soft); color:#52525b; } .chip.good { background:var(--good-bg); color:var(--good); }
.kpis { display:grid; grid-template-columns:repeat(4, 1fr); border-top:1px solid var(--line); margin-top:20px; }
.kpi { padding:14px 16px 2px 0; }
.kpi + .kpi { border-left:1px solid var(--line); padding-left:16px; }
.kpi .k { font-size:13px; color:var(--muted); }
.kpi .v { font-size:22px; font-weight:700; font-variant-numeric:tabular-nums; letter-spacing:-0.01em; }
.kpi .s { font-size:12.5px; color:var(--faint); }
[title] { text-decoration:none; }
.has-tip { cursor:help; border-bottom:1px dotted var(--faint); }
.chart-title { font-size:18px; font-weight:700; letter-spacing:-0.01em; margin:0; }
.chart-sub { color:var(--muted); font-size:14px; margin:2px 0 8px; }
/* accuracy */
.timeline { display:flex; gap:6px; align-items:stretch; flex-wrap:wrap; margin:16px 0 18px; }
.step { flex:1 1 140px; border-top:3px solid var(--faint); padding:8px 2px 0; }
.step b { display:block; font-size:15px; } .step span { color:var(--muted); font-size:13px; }
.step.eval { border-top-color:var(--blue); }
.freeze { flex:0 0 auto; align-self:center; font-size:13px; font-weight:700; color:var(--ink); padding:0 8px; }
.season .name { font-weight:700; }
.season .nums { display:flex; gap:34px; margin:6px 0 12px; }
.season .num { font-size:44px; font-weight:800; letter-spacing:-0.03em; line-height:1.05; font-variant-numeric:tabular-nums; }
.season .num.pred { color:var(--blue); } .season .num.obs { color:#52525b; }
.season .num-k { color:var(--muted); font-size:14px; }
.bars { display:grid; grid-template-columns:auto 1fr; gap:5px 10px; align-items:center; font-size:12.5px; color:var(--muted); }
.bar { height:8px; border-radius:4px; background:var(--soft); position:relative; }
.bar i { position:absolute; left:0; top:0; bottom:0; border-radius:4px; }
.foot { color:var(--faint); font-size:13px; margin-top:12px; }
.cmp { display:grid; grid-template-columns:1fr auto auto; gap:12px 22px; align-items:baseline; margin-top:6px; }
.cmp .h { font-size:12.5px; color:var(--muted); font-weight:600; }
.cmp .m { font-weight:600; } .cmp .n { font-variant-numeric:tabular-nums; text-align:right; font-size:18px; }
.cmp .n.final { font-weight:800; color:var(--blue); }
.accordion { --bs-accordion-border-color: var(--line); --bs-accordion-active-bg:#fff; --bs-accordion-active-color:var(--ink); }
.accordion-button { font-weight:600; }
table.table { font-size:14px; font-variant-numeric:tabular-nums; }
"

# Writes each slider's value next to its name as it moves (same format as format_value()).
SCRIPT <- "
$(document).on('shiny:inputchanged', function(e) {
  var el = document.getElementById('val-' + e.name);
  if (!el || e.value === null) return;
  var v = +e.value, t = v.toFixed(+el.dataset.digits);
  if (el.dataset.sign === '1' && v > 0) t = '+' + t;
  el.innerHTML = t + el.dataset.unit;
});
"

# ------------------------------------------------------------------------------ controls
SLIDER_STYLE <- data.table(
  column = c("gap", FEATURES$column),
  label = c("Gap to the rival", "Tyre age difference", "Recent pace", "Traffic where you rejoin",
            "Pit-lane time", "Passing rate at the circuit", "Track temperature"),
  unit = c(" s", " laps", " s/lap", " cars", " s", "", " &deg;C"),
  digits = c(2, 0, 2, 0, 1, 3, 0),
  sign = c(FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE),
  left = c("Right behind", "Yours newer", "You faster", "Clear air", "Short lane", "Hard to pass", "Cool"),
  right = c("Far back", "Yours older", "You slower", "Traffic", "Long lane", "Easy to pass", "Hot"))

#' A value written the way the page's JavaScript writes it (keep the two in step).
format_value <- function(col, v) {
  st <- SLIDER_STYLE[column == col]
  txt <- formatC(v, format = "f", digits = st$digits)
  if (st$sign && v > 0) txt <- paste0("+", txt)
  paste0(txt, st$unit)
}

nice_slider <- function(id, min, max, value, step, weak = FALSE, help = NULL) {
  st <- SLIDER_STYLE[column == id]
  div(class = "ctl", title = help,
      div(class = "ctl-head", span(class = "ctl-name", st$label, if (weak) span(class = "weak", "weak")),
          span(class = "ctl-val", id = paste0("val-", id), `data-unit` = st$unit,
               `data-digits` = st$digits, `data-sign` = as.integer(st$sign), HTML(format_value(id, value)))),
      sliderInput(id, NULL, min = min, max = max, value = value, step = step, ticks = FALSE, width = "100%"),
      div(class = "ctl-ends", span(st$left), span(st$right)))
}

seg <- function(id, choices, selected = choices[[1]], inline = FALSE)
  div(class = paste("seg", if (inline) "inline"), radioButtons(id, NULL, choices = choices, selected = selected, inline = TRUE))

# ------------------------------------------------------------------------------ What-if

ui_chip <- function(cls, text, tip) span(class = paste("chip", cls), title = tip, text)
ui_kpi <- function(k, v, s = NULL, tip = NULL) div(class = "kpi", div(class = "k", span(class = if (!is.null(tip)) "has-tip", title = tip, k)),
                                                   div(class = "v", v), if (!is.null(s)) div(class = "s", s))

#' The What-if result: the big chance, its warning chips and the row of four numbers.
whatif_hero <- function(gap, g, p, unsupported, chips, kpis) {
  tagList(
    div(class = "eyebrow", sprintf("%.2f s behind · rival pits %s", gap,
                                   if (g == "d1") "next lap" else "2-3 laps later")),
    div(class = if (unsupported) "big unsupported" else "big", style = paste0("color:", GROUP_COLOUR[[g]]), pct(p)),
    div(class = "big-sub", "chance the undercut sticks"),
    div(class = "chips", chips),
    div(class = "kpis", kpis))
}

#' Title and subtitle above the chance-by-gap chart.
whatif_curve_head <- function(p50, n_curves) {
  title <- if (grepl(" s$", p50)) sprintf("Worth it up to about %s behind", p50) else paste("Chance by gap:", p50, "for 50%")
  sub <- if (n_curves == 1) "Primary outcome: measured from the later out-lap, so only the chosen response is shown."
         else "Bold line: the response you picked. Shading: likely range."
  tagList(h3(class = "chart-title", title), p(class = "chart-sub", sub))
}

plot_theme <- function(size = 15) theme_minimal(base_size = size) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        panel.grid.major.y = element_line(colour = GRIDC), axis.title = element_text(colour = MUTED, size = size * 0.85),
        axis.text = element_text(colour = MUTED), legend.position = "top", legend.justification = "left",
        legend.text = element_text(colour = INK, size = size * 0.9), plot.margin = margin(4, 12, 4, 4))

#' The chance across every gap: the chosen response bold with its likely range, the
#' other response thin, the typical pit cycle dashed when the inputs differ from it, the
#' 50% and 25% crossings and the current setting.
whatif_curve_plot <- function(curves, g, point, gap, plain = NULL) {
  cs <- rbindlist(curves); col <- GROUP_COLOUR[[g]]
  sel <- cs[delay_group == g]; pt <- point
  cr <- attr(curves[[g]], "crossings")
  marks <- data.table(x = cr, y = c(0.5, 0.25))[is.finite(x)]
  p <- ggplot() +
    geom_hline(yintercept = c(0.25, 0.5), colour = "#d4d4d8", linewidth = 0.4) +
    annotate("text", x = 6, y = c(0.5, 0.25), label = c("50%", "25%"), hjust = 1, vjust = -0.5, size = 3.6, colour = "#a1a1aa") +
    geom_ribbon(data = sel, aes(gap_sec, ymin = lo, ymax = hi), fill = col, alpha = 0.10) +
    geom_line(data = cs, aes(gap_sec, p, colour = delay_group, linewidth = delay_group == g), lineend = "round") +
    scale_linewidth_manual(values = c(`TRUE` = 2, `FALSE` = 0.7), guide = "none") +
    scale_colour_manual(values = GROUP_COLOUR, labels = GROUP_LABEL, name = NULL)
  if (!is.null(plain))
    p <- p + geom_line(data = plain, aes(gap_sec, p, linetype = "Typical pit cycle"), colour = col, linewidth = 0.6) +
      scale_linetype_manual(values = c("Typical pit cycle" = "22"), name = NULL)
  if (nrow(marks))
    p <- p + geom_point(data = marks, aes(x, y), shape = 21, size = 3, stroke = 1.2, colour = col, fill = "white")
  p + geom_point(aes(x = gap, y = pt$p), size = 6, colour = "white") +
    geom_point(aes(x = gap, y = pt$p), size = 4.2, colour = col) +
    annotate("text", x = gap, y = pt$p, label = pct(pt$p), vjust = -1.1, hjust = if (gap > 5) 1 else 0.3,
             fontface = "bold", colour = col, size = 5.2) +
    scale_x_continuous("Gap to the rival when you pit (s)", limits = c(0, 6), breaks = 0:6, expand = expansion(add = 0.05)) +
    scale_y_continuous(NULL, limits = c(0, 1.05), breaks = seq(0, 1, 0.25), labels = function(x) pct(x)) +
    guides(colour = guide_legend(order = 1, override.aes = list(linewidth = 1.4)), linetype = guide_legend(order = 2)) +
    plot_theme()
}

#' What moves the chance most: each input from its 10th to its 90th percentile.
whatif_swings_plot <- function(sw, g) {
  if (!nrow(sw)) return(ggplot() + annotate("text", 0, 0, label = "The gap-only model uses no other input.", colour = MUTED) + theme_void())
  sw <- sw[order(abs(p_high - p_low))]
  sw[, label := factor(label, levels = label)]
  up <- sw$p_high >= sw$p_low
  ggplot(sw, aes(y = label)) +
    geom_vline(xintercept = sw$p_now[1], colour = GROUP_COLOUR[[g]], linewidth = 0.6) +
    geom_segment(aes(x = p_low, xend = p_high, yend = label), colour = ifelse(up, "#bbf7d0", "#fecaca"), linewidth = 6, lineend = "round") +
    geom_point(aes(x = p_high), colour = ifelse(up, "#15803d", "#b91c1c"), size = 3) +
    scale_x_continuous("Chance if only this input moves (dot: its 90th percentile)", labels = function(x) pct(x)) +
    labs(y = NULL) + plot_theme(14) + theme(panel.grid.major.x = element_line(colour = GRIDC), panel.grid.major.y = element_blank())
}

#' "About this model": what the What-if chance is and is not.
whatif_about <- function(n_pairs, n_races) {
  tagList(
    p(sprintf(paste(
      "A logistic regression with a separate starting level for each race, refitted here on %d pit cycles from %d races",
      "(2018 to 2023, the report's window). Pit Wall and Accuracy use the same model frozen on 2018 to 2024, so their",
      "chances can differ slightly. The chance is for a new race, averaging over how undercut-friendly races are.",
      "The likely range holds the race SD fixed and omits its estimation uncertainty; the report's bands use 1,000",
      "whole-race refits."), n_pairs, n_races)),
    p("Only the gap, the rival's response and recent pace hold up on seasons the model did not see. Cars between is held",
      "at none, as in the report. The model's chances run somewhat too extreme, and undercuts worked less often in 2022",
      "and 2023 (about 18% to 20%) than in 2018 to 2021 (about 26%)."),
    p("An association learnt from past races, not a promise: it cannot see tyre compounds, team orders or a later safety car."))
}

# ------------------------------------------------------------------------------ Accuracy
ACC_SEASONS <- c(test = "2025", transfer = "2026")
ACC_SEASON_NAME <- c(test = "held-out test", transfer = "transfer check")

#' Train, tune, freeze, test: the seasons in order, with pairs and races.
accuracy_timeline <- function(tr, tu, test, transfer) {
  pairs_of <- function(n, r) if (length(n) == 1 && !is.na(n)) sprintf("%d pairs · %d races", n, r) else " "
  step <- function(cls, years, what, sub) div(class = paste("step", cls), tags$b(years), span(what), br(), span(sub))
  div(class = "timeline",
    step("", "2018-2023", "Train", pairs_of(tr$pairs, tr$races)),
    step("", "2024", "Tune and choose", pairs_of(tu$scored_pairs, tu$scored_races)),
    div(class = "freeze", "❄ Frozen"),
    step("eval", "2025", "Held-out test", pairs_of(test$scored_pairs, test$scored_races)),
    step("eval", "2026", "Transfer check", pairs_of(transfer$scored_pairs, transfer$scored_races)))
}

#' One season's saved score: predicted against happened.
accuracy_season_card <- function(x, sp) {
  if (nrow(x) != 1) return(card(card_body(p("Saved results unavailable."))))
  w <- function(v) sprintf("%.1f%%", 100 * min(max(v / 0.5, 0), 1))
  card(card_body(class = "season",
    div(class = "name", sprintf("%s · %s", ACC_SEASONS[[sp]], ACC_SEASON_NAME[[sp]])),
    div(class = "nums",
      div(div(class = "num pred", pct1(x$mean_prediction)), div(class = "num-k", "predicted")),
      div(div(class = "num obs", pct1(x$observed_rate)), div(class = "num-k", "happened"))),
    div(class = "bars",
      span("predicted"), div(class = "bar", tags$i(style = sprintf("width:%s; background:%s", w(x$mean_prediction), BLUE))),
      span("happened"), div(class = "bar", tags$i(style = sprintf("width:%s; background:#71717a", w(x$observed_rate))))),
    div(class = "foot", sprintf("%d pairs · %d races · %d without a result · off by %s",
                                x$scored_pairs, x$scored_races, x$missing_outcome, pts(x$calibration_bias)))))
}

#' Predicted against happened, by group of predicted chance.
accuracy_calibration_plot <- function(x) {
  ggplot(x, aes(mean_prediction, observed_rate)) +
    annotate("polygon", x = c(0, 1, 1), y = c(0, 0, 1), fill = "#fee2e2", alpha = 0.45) +
    annotate("text", x = 0.97, y = 0.05, label = "too optimistic", hjust = 1, colour = "#b91c1c", size = 4.2) +
    annotate("text", x = 0.03, y = 0.95, label = "too cautious", hjust = 0, colour = MUTED, size = 4.2) +
    geom_abline(slope = 1, intercept = 0, colour = "#a1a1aa", linetype = "22") +
    geom_point(aes(size = n), colour = BLUE, alpha = 0.9) +
    geom_text(aes(x = mean_prediction + 0.03 + 0.006 * sqrt(n), label = n), colour = MUTED, size = 3.6, hjust = 0) +
    scale_size_area(max_size = 14, guide = "none") +
    scale_x_continuous("Predicted chance", breaks = seq(0, 1, 0.25), labels = function(v) pct(v)) +
    scale_y_continuous("Happened", breaks = seq(0, 1, 0.25), labels = function(v) pct(v)) +
    coord_fixed(xlim = c(0, 1), ylim = c(0, 1), expand = FALSE, clip = "off") +
    theme_minimal(base_size = 15) +
    theme(panel.grid.minor = element_blank(), panel.grid.major = element_line(colour = GRIDC),
          axis.title = element_text(colour = MUTED, size = 13), axis.text = element_text(colour = MUTED),
          plot.margin = margin(6, 18, 6, 6))
}

#' The final model against the gap-only one on the same pairs (from accuracy_compare()).
accuracy_compare_card <- function(cmp, sp) {
  if (is.null(cmp)) return(p("A same-pairs comparison is unavailable for this selection."))
  f <- cmp$final; b <- cmp$base
  within <- is.finite(cmp$ll_lo) && cmp$ll_lo <= 0 && cmp$ll_hi >= 0
  verdict <- if (!is.finite(cmp$ll_lo)) span(class = "chip flat", "No interval saved")
    else if (within) span(class = "chip flat", title = "The 95% paired race-bootstrap interval for the log-loss difference includes zero.", "Difference within noise")
    else if (cmp$ll_hi < 0) span(class = "chip good", "Final model better") else span(class = "chip warn", "Gap-only better")
  row <- function(m, fv, bv, tip) tagList(div(class = "m", span(class = "has-tip", title = tip, m)),
                                         div(class = "n final", fv), div(class = "n", bv))
  tagList(
    h3(class = "chart-title", "Against a gap-only model"),
    p(class = "chart-sub", sprintf("%s, same %d pairs. Lower is better.", ACC_SEASONS[[sp]], f$scored_pairs)),
    div(class = "cmp",
      div(class = "h", ""), div(class = "h", style = "color:#2563eb", "Final"), div(class = "h", "Gap only"),
      row("Log loss", sprintf("%.3f", f$log_loss), sprintf("%.3f", b$log_loss), "Penalises confident misses most."),
      row("Brier score", sprintf("%.3f", f$brier), sprintf("%.3f", b$brier), "Mean squared error of the chance."),
      row("Off by", pts(f$calibration_bias), pts(b$calibration_bias), "Average predicted minus happened.")),
    div(style = "margin-top:18px", verdict),
    if (is.finite(cmp$ll_lo)) p(class = "foot", sprintf("Log-loss difference %+.3f (95%% paired interval %+.3f to %+.3f, %s race resamples).",
                                                       cmp$ll_diff, cmp$ll_lo, cmp$ll_hi, format(2000, big.mark = ","))))
}

#' The calibration groups as a table.
accuracy_bins_table <- function(x) data.frame(Group = sprintf("%d%% to %d%%", 20 * (x$bin - 1), 20 * x$bin), Predicted = pct1(x$mean_prediction),
                                              Happened = pct1(x$observed_rate), Pairs = x$n, Races = x$races)

#' The training-season check: one line and a table by left-out season.
accuracy_cv_note <- function(x) {
  if (nrow(x) != 1) return(NULL)
  p(class = "chart-sub", sprintf(paste("Each season left out of the fit in turn (%d pairs, %d races). Final minus gap-only log loss",
                                       "%+.3f, 95%% race-bootstrap interval %+.3f to %+.3f."), x$pairs, x$races,
                                 x$log_loss_minus_baseline, x$diff_lo, x$diff_hi))
}
accuracy_cv_table <- function(x) data.frame(Season = as.character(x$held_out_season), Pairs = x$pairs, Races = x$races,
                                            `Gap only` = sprintf("%.3f", x$baseline_gap_v1), Final = sprintf("%.3f", x$final_v1),
                                            Difference = sprintf("%+.3f", x$final_v1 - x$baseline_gap_v1), check.names = FALSE)

# ------------------------------------------------------------------------------ Pit Wall
# Everything the Pit Wall tab draws (until #85 in R/dashboard/pitwall_tab.R).

PW_COL <- c(chaser = "#2563eb", leader = "#ea580c", good = "#15803d", warning = "#b45309", critical = "#b91c1c",
            text = "#18181b", muted = "#71717a", faint = "#a1a1aa", grid = "#ececef", line = "#e4e4e7",
            card = "#ffffff", soft = "#f1f1f3", accent = "#e10600")
PW_COMPOUND <- list(SOFT = c("S", "#e5484d"), MEDIUM = c("M", "#eab308"), HARD = c("H", "#a1a1aa"),
                    INTERMEDIATE = c("I", "#16a34a"), WET = c("W", "#2563eb"))
PW_STATUS <- c(stop = "another pit stop in the follow-up laps", neutralised = "a safety car or virtual safety car",
               wet = "rain", retired = "a retirement", missing_timing = "missing timing")

#' Whole percent, halves rounded up (as the class page did).
pw_pct <- function(p) if (length(p) != 1 || is.na(p)) "n/a" else paste0(floor(100 * p + 0.5), "%")
pw_sign <- function(v) if (!is.na(v) && v > 0) "+" else ""

#' What is happening on lap k of battle b (the line above the two cars).
pw_phase <- function(b, k) {
  c <- b$chaser_code; l <- b$leader_code
  if (k < b$ref_lap) return(sprintf("Lap %d \u00b7 %s stuck behind %s. Box or stay out?", k, c, l))
  if (k == b$ref_lap) return(sprintf("Lap %d \u00b7 The real call: %s's team boxed.", k, c))
  if (k == b$chaser_stop_lap) return(sprintf("Lap %d \u00b7 %s dives into the pits.", k, c))
  if (k == b$chaser_stop_lap + 1 && k < b$leader_stop_lap) return(sprintf("Lap %d \u00b7 %s on fresh tyres. %s stays out.", k, c, l))
  if (k < b$leader_stop_lap) return(sprintf("Lap %d \u00b7 %s still out on old tyres.", k, l))
  if (k == b$leader_stop_lap)
    return(sprintf("Lap %d \u00b7 %s responds and boxes, %d lap%s later.", k, l, b$delay, if (b$delay > 1) "s" else ""))
  if (k == b$comparison_lap) return(sprintf("Lap %d \u00b7 Both on new tyres. Who is ahead?", k))
  sprintf("Lap %d \u00b7 Holding on? (%d of 3 laps)", k, k - b$comparison_lap)
}

pw_in_pit <- function(stop_lap, k) if (k == stop_lap) "in-lap" else if (k == stop_lap + 1) "out-lap" else ""

# ------------------------------------------------------------------------------ Pit Wall look
PITWALL_STYLE <- "
.tab-content > .tab-pane.pitwall-pane { padding: 12px 22px 8px; max-width: 1600px; }
.pw { display:flex; flex-direction:column; gap:14px; font-size:clamp(13px, 1.05vw, 17px); line-height:1.4; }
.pw .form-group { margin:0; }
.pw-head { display:flex; align-items:center; gap:12px; flex-wrap:wrap; }
.pw-head .shiny-input-container { width:auto !important; }
.pw select, .pw .pw-btn { font:inherit; font-size:1em; color:var(--ink); background-color:#fff; border:1px solid var(--line);
  border-radius:10px; padding:7px 12px; cursor:pointer; box-shadow:none; line-height:1.4; }
.pw select { padding-right:2.2em; appearance:none; -webkit-appearance:none; background-repeat:no-repeat; background-position:right .8em center;
  background-size:12px; background-image:url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Cpath fill='none' stroke='%2318181b' stroke-width='2' d='m2 5 6 6 6-6'/%3E%3C/svg%3E\"); }
.pw select:hover, .pw .pw-btn:hover { border-color:var(--faint); background-color:#fff; }
.pw #pw_race { max-width:15em; } .pw #pw_battle { max-width:24em; }
.pw .pw-btn.ghost { background-color:transparent; }
.pw .pw-btn.help { width:2.1em; height:2.1em; padding:0; border-radius:50%; color:var(--muted); }
.pw .pw-btn.primary { background-color:var(--red); border-color:var(--red); color:#fff; font-weight:700; padding:9px 18px; }
.pw .pw-btn.primary:hover { background-color:var(--red); border-color:var(--red); color:#fff; }
.pw .pw-btn.primary:disabled { opacity:.3; cursor:default; }
.pw #pw_chart { min-height:230px; }
.pw .pcard { background:#fff; border:1px solid var(--line); border-radius:14px; padding:18px 20px; }
.pw-top { display:grid; grid-template-columns:minmax(320px, 1fr) minmax(0, 2fr); gap:14px; }
.pw-call { position:relative; overflow:hidden; display:flex; flex-direction:column; gap:6px; min-height:100%; }
.pw-call .eb { color:var(--muted); font-size:.9em; } .pw-call .eb b { color:var(--ink); }
.pw-verdict { display:flex; align-items:center; gap:10px; margin-top:4px; }
.pw-verdict .dot { width:14px; height:14px; border-radius:50%; flex:none; }
.pw-verdict .word { font-size:1.5em; font-weight:800; letter-spacing:.02em; }
.pw-chance { display:flex; align-items:baseline; gap:12px; }
.pw-chance .num { font-size:4.6em; font-weight:800; line-height:1; letter-spacing:-.04em; font-variant-numeric:tabular-nums; }
.pw-chance .of { color:var(--muted); max-width:9em; line-height:1.25; }
.pw-bullet { position:relative; height:10px; border-radius:5px; margin-top:10px; overflow:hidden;
  background:linear-gradient(to right, var(--bad-bg) 0 25%, var(--warn-bg) 25% 50%, var(--good-bg) 50% 100%); }
.pw-bullet .fill { position:absolute; left:0; top:0; bottom:0; border-radius:5px; }
.pw-scale { position:relative; height:1.2em; font-size:.72em; color:var(--muted); }
.pw-scale span { position:absolute; transform:translateX(-50%); }
.pw-split { color:var(--muted); font-size:.85em; margin-top:4px; cursor:help; }
.pw-split b { color:var(--ink); font-variant-numeric:tabular-nums; }
.pw-trust { font-size:.8em; border-radius:999px; padding:3px 10px; align-self:flex-start; cursor:help; font-weight:600; }
.pw-trust.rough { background:var(--warn-bg); color:var(--warn); } .pw-trust.none { background:var(--bad-bg); color:var(--bad); }
.pw-call.dim .pw-verdict, .pw-call.dim .pw-chance, .pw-call.dim .pw-bullet, .pw-call.dim .pw-split { opacity:.35; }
.pw-realcall { position:absolute; right:16px; top:16px; font-size:.72em; font-weight:700; letter-spacing:.06em; text-transform:uppercase;
  color:var(--red); border:1.5px solid var(--red); border-radius:999px; padding:2px 9px; }
.pw-result { position:absolute; inset:0; z-index:3; padding:20px; border-radius:14px; background:#fff;
  display:flex; flex-direction:column; justify-content:center; gap:8px; animation:pwpop .35s ease; }
.pw-result .eb { color:var(--muted); }
.pw-result .head { font-size:1.9em; font-weight:800; letter-spacing:.01em; line-height:1.1; }
.pw-result .said { color:var(--muted); font-size:.9em; } .pw-result .again { color:var(--faint); font-size:.75em; margin-top:6px; }
.pw-result.good { box-shadow:inset 0 0 0 2px var(--good); } .pw-result.good .head { color:var(--good); }
.pw-result.bad { box-shadow:inset 0 0 0 2px var(--bad); } .pw-result.bad .head { color:var(--bad); }
.pw-result.none { box-shadow:inset 0 0 0 2px var(--faint); }
@keyframes pwpop { from { transform:scale(.98); opacity:0; } to { transform:none; opacity:1; } }
.pw-track { display:grid; grid-template-rows:auto 1fr auto; gap:6px; min-height:0; }
.pw-phase { font-size:1.2em; font-weight:700; letter-spacing:-.01em; min-height:1.4em; }
.pw-feats { display:flex; gap:22px; flex-wrap:wrap; border-top:1px solid var(--line); padding-top:10px; }
.pw-feat .k { color:var(--muted); font-size:.75em; }
.pw-feat .v { font-weight:700; font-variant-numeric:tabular-nums; }
.pw-feat.pw-weak .v { color:var(--muted); font-weight:500; }
.pw-feat.pw-weak .k::after { content:' \\00b7  weak'; color:var(--faint); }
.pw-chart { padding-bottom:10px; }
.pw-chart-head { display:flex; align-items:center; justify-content:space-between; gap:12px; }
.pw-chart-head h3 { margin:0; font-size:1em; font-weight:700; }
.pw-chart-head h3 small { color:var(--muted); font-weight:400; font-size:1em; }
.pw-hover { color:var(--muted); font-size:.85em; margin-left:auto; font-variant-numeric:tabular-nums; }
.pw-controls { display:grid; grid-template-columns:auto auto auto 1fr auto; gap:10px; align-items:center; }
.pw-controls .shiny-input-container { width:100% !important; }
.pw-foot { color:var(--muted); font-size:.75em; display:flex; gap:6px 18px; flex-wrap:wrap; }
.pw-foot b { color:var(--ink); font-weight:600; }
.pw-keys { display:none; position:fixed; right:22px; top:120px; z-index:20; background:#fff; border:1px solid var(--line);
  border-radius:12px; padding:12px 16px; font-size:.85em; box-shadow:0 8px 24px #0000001f; line-height:1.9; }
.pw-keys.show { display:block; }
.pw-keys kbd { font-family:ui-monospace, Menlo, Consolas, monospace; color:var(--ink); background:#fff; border:1px solid var(--line);
  border-radius:5px; padding:0 5px; margin-right:4px; }
@media (max-width:1000px) { .pw-top { grid-template-columns:1fr; } }
"

# Keyboard shortcuts while the Pit Wall tab is open: each key is passed to the server.
PITWALL_SCRIPT <- "
$(document).on('keydown', function(e) {
  var tab = document.querySelector('#tab a.nav-link.active');
  if (!tab || tab.getAttribute('data-value') !== 'pitwall' || /^(SELECT|INPUT|TEXTAREA)$/.test(e.target.tagName)) return;
  var k = e.key.toLowerCase();
  if (k === 'escape') { $('#pw-keys').removeClass('show'); return; }
  if (['arrowleft', 'arrowright', ' ', 'r', 'n', 's'].indexOf(k) < 0) return;
  e.preventDefault();
  Shiny.setInputValue('pw_key', k, {priority: 'event'});
});
Shiny.addCustomMessageHandler('pw-disable', function(m) { var b = document.getElementById(m.id); if (b) b.disabled = m.disabled; });
"

pw_button <- function(id, label, class = "", title = NULL, ...)
  actionButton(id, HTML(label), class = paste("pw-btn", class), title = title, ...)

# ------------------------------------------------------------------------------ Pit Wall cards
#' The race engineer's call for a chance.
pitwall_call <- function(p) {
  if (is.na(p)) return(list(word = "NO CALL", key = "faint"))
  if (p >= 0.5) return(list(word = "BOX NOW", key = "good"))
  if (p >= 0.25) return(list(word = "MARGINAL", key = "warning"))
  list(word = "STAY OUT", key = "critical")
}

#' The call card for the lap shown: `s` is that lap's row of laps.csv, `k` the lap on
#' screen, `trust` its note (trust_note()), `result` the Reveal card or NULL and
#' `share_d1` the training share of one-lap responses.
pw_call_card <- function(b, s, k, trust, result, share_d1) {
  decision <- k <= b$ref_lap
  cl <- pitwall_call(s$p); colour <- PW_COL[[cl$key]]
  tip <- if (is.na(s$p)) (if (!is.na(s$note) && nzchar(s$note)) paste("Model not used:", s$note) else "")
         else if (identical(s$note, "not green")) "Flags out this lap: the model knows green-flag laps only" else ""
  div(class = paste("pw-call", if (!decision) "dim"), style = "padding:18px 20px; height:100%", `aria-live` = "polite",
    if (k >= b$ref_lap) div(class = "pw-realcall", "Real call"),
    result,
    div(class = "eb", "If ", tags$b(b$chaser_code), " boxes after lap ", s$lap),
    div(class = "pw-verdict", title = tip, span(class = "dot", style = paste0("background:", colour)),
        span(class = "word", style = paste0("color:", colour), cl$word)),
    div(class = "pw-chance", div(class = "num", pw_pct(s$p)), div(class = "of", "chance the undercut sticks")),
    div(class = "pw-bullet", div(class = "fill", style = sprintf("width:%.4f%%; background:%s", if (is.na(s$p)) 0 else 100 * s$p, colour))),
    div(class = "pw-scale", span(style = "left:12.5%", "stay out"), span(style = "left:37.5%", "marginal"), span(style = "left:75%", "box now")),
    div(class = "pw-split", title = sprintf("The big number blends the two as often as they happened in 2018 to 2023 (%s of rivals pitted the next lap).",
                                            pw_pct(share_d1)),
        "Rival pits next lap ", tags$b(pw_pct(s$p_d1)), HTML(" &middot; waits 2&ndash;3 laps "), tags$b(pw_pct(s$p_d23))),
    if (!is.null(trust)) span(class = paste("pw-trust", trust$level), title = trust$text, paste(trust$short, "\u24d8")))
}

#' The inputs under the two cars for the lap shown (row `s` of laps.csv).
pw_feature_tiles <- function(s) {
  f <- function(v, fmt, unit = "") if (is.na(v)) "n/a" else paste0(pw_sign(v), sprintf(fmt, v), unit)
  tiles <- list(
    list("Gap", if (is.na(s$gap)) "n/a" else sprintf("%.2f s", s$gap), FALSE),
    list("Pace, last 3 laps", f(s$recent_pace_diff_sec, "%.2f", " s"), FALSE),
    list("Tyre age diff", f(s$tyre_age_diff, "%s", " laps"), TRUE),
    list("Traffic after stop", if (is.na(s$rejoin_traffic_cars)) "n/a" else paste(s$rejoin_traffic_cars, "cars"), TRUE),
    list("Track temp", if (is.na(s$track_temp_c)) "n/a" else sprintf("%.0f \u00b0C", s$track_temp_c), TRUE))
  # weak: effects not confirmed in past seasons (issue #76). Cars between is not shown
  # (D-023): the frozen chance still uses each lap's recorded value, but it is not a
  # driver of the call that the screen explains.
  lapply(tiles, function(t) div(class = paste("pw-feat", if (t[[3]]) "pw-weak"), div(class = "k", t[[1]]), div(class = "v", t[[2]])))
}

#' The lap chart's title for its two views.
pw_chart_title <- function(mode) {
  if (identical(mode, "gap")) tags$h3("Gap ", tags$small(HTML("&middot; seconds ahead (+) or behind (&minus;) the rival")))
  else tags$h3("Chance, lap by lap ", tags$small(HTML("&middot; if the chaser boxed after that lap")))
}

#' The value under the pointer on the lap chart (`d` from pw_chart_data()).
pw_hover_text <- function(h, d) {
  if (is.null(h)) return(NULL)
  k <- round(h$x); p <- d$pts[k_ == k & k_ <= d$until]
  if (!nrow(p)) return(NULL)
  v <- if (is.na(p$v)) "n/a" else if (d$mode == "chance") pw_pct(p$v)
       else sprintf("%s %.2f s", if (p$v >= 0) "ahead by" else "behind by", abs(p$v))
  span("Lap ", k, ": ", tags$b(v), if (!is.na(p$note) && nzchar(p$note)) paste(" \u00b7", p$note))
}

#' The Reveal card for one battle: `res` is that battle's recorded result, which the app
#' reads only after its Reveal (D-020).
pw_result_card <- function(b, ref, res) {
  c <- b$chaser_code; l <- b$leader_code
  said <- HTML(sprintf("The model said <b>%s</b> at the call (%s); with %s waiting %d lap%s, <b>%s</b>.",
                       pw_pct(ref$p), tolower(pitwall_call(ref$p)$word), l, b$delay, if (b$delay > 1) "s" else "", pw_pct(b$frozen_p)))
  if (identical(res$success, 1L)) {
    cls <- "good"; head <- "Undercut worked"; text <- sprintf("%s came out ahead of %s and stayed there for 3 laps.", c, l)
  } else if (identical(res$success, 0L)) {
    cls <- "bad"; head <- "Undercut failed"
    text <- if (isTRUE(res$gap_at_comparison > 0)) sprintf("%s was %.1f s ahead once both had new tyres.", l, res$gap_at_comparison)
            else sprintf("%s came out ahead but did not stay ahead for all 3 laps.", c)
  } else {
    cls <- "none"; head <- "No verdict"
    why <- if (!is.na(res$status) && res$status %in% names(PW_STATUS)) PW_STATUS[[res$status]] else res$status
    text <- sprintf("The 3-lap follow-up was cut short by %s, so it is not counted.", why)
  }
  div(class = paste("pw-result", cls), `aria-live` = "polite",
      div(class = "eb", "What happened"), div(class = "head", head), div(text), div(class = "said", said),
      div(class = "again", "Scrub back to replay"))
}

# ------------------------------------------------------------------------------ the two cars
#' The two cars on a gap ruler: direction of travel to the right, the leader at 0 s.
pw_strip_plot <- function(b, r, k) {
  u <- function(s) -pmax(-2, pmin(8, s))                 # position along the ruler (seconds ahead of 0)
  pitc <- pw_in_pit(b$chaser_stop_lap, k); pitl <- pw_in_pit(b$leader_stop_lap, k)
  # The gap means something before the first stop and from the comparison lap (the later out-lap) on.
  timed <- !is.na(r$gap) && (k < b$chaser_stop_lap || k >= b$comparison_lap)
  gap <- if (timed) r$gap else NA_real_
  c_ahead <- (if (is.na(r$pos_c)) 99 else r$pos_c) < (if (is.na(r$pos_l)) 99 else r$pos_l)
  if (is.na(gap)) { lx <- if (c_ahead) -4 else -2; cx <- if (c_ahead) -2 else -4 }     # pit-stop lap: by position only
  else { lx <- if (gap >= 0) u(0) else u(-gap); cx <- if (gap >= 0) u(gap) else u(0) }
  cmp <- function(x) if (!is.na(x) && x %in% names(PW_COMPOUND)) PW_COMPOUND[[x]] else c("?", PW_COL[["faint"]])
  tyre <- function(n, cm, tag) paste0(cmp(cm)[1], " \u00b7 ", if (is.na(n)) "?" else n, " lap", if (identical(n, 1L)) "" else "s",
                                      if (nzchar(tag)) paste0(" \u00b7 ", tag) else "")
  pos <- function(p) if (is.na(p)) "?" else p
  extra <- if (is.na(gap)) "" else sprintf(" \u00b7 %.1f s %s", abs(gap), if (gap >= 0) "behind" else "ahead")
  cars <- data.frame(x = c(lx, cx), fill = c(PW_COL[["leader"]], PW_COL[["chaser"]]),
                     dot = c(cmp(r$cmp_l)[2], cmp(r$cmp_c)[2]),
                     y1 = c(1.15, -1.2), y2 = c(0.78, -1.57),
                     l1 = c(sprintf("%s P%s", b$leader_code, pos(r$pos_l)), sprintf("%s P%s%s", b$chaser_code, pos(r$pos_c), extra)),
                     l2 = c(tyre(r$tyre_l, r$cmp_l, pitl), tyre(r$tyre_c, r$cmp_c, pitc)))
  ticks <- data.frame(x = u(seq(0, 8, 2)), lab = paste(seq(0, 8, 2), "s"))
  p <- ggplot() +
    annotate("segment", x = -8, xend = 2, y = 0, yend = 0, colour = PW_COL[["line"]], linewidth = 1.6, lineend = "round") +
    geom_text(data = ticks, aes(x, -0.42, label = lab), colour = PW_COL[["faint"]], size = 3.1) +
    annotate("text", x = 2, y = 1.75, label = "direction of travel \u2192", hjust = 1, colour = PW_COL[["faint"]], size = 3.1) +
    geom_point(data = cars, aes(x, 0), shape = 21, size = 7.4, stroke = 1.6, fill = cars$fill, colour = PW_COL[["card"]]) +
    geom_point(data = cars, aes(x, 0), size = 2.4, colour = cars$dot) +
    geom_text(data = cars, aes(x, y1, label = l1), fontface = "bold", colour = PW_COL[["text"]], size = 3.9) +
    geom_text(data = cars, aes(x, y2, label = l2), colour = PW_COL[["muted"]], size = 3.2)
  if (is.na(gap))
    p <- p + annotate("text", x = -8, y = 1.75, label = "Pit stops this lap: gap not comparable", hjust = 0,
                      colour = PW_COL[["warning"]], fontface = "bold", size = 3.3)
  p + scale_x_continuous(limits = c(-8.4, 2.4), expand = c(0, 0)) + scale_y_continuous(limits = c(-1.85, 1.95), expand = c(0, 0)) +
    theme_void() + theme(plot.margin = margin(0, 0, 0, 0))
}

# ------------------------------------------------------------------------------ the lap chart
#' Points and scales for the chart's two views (chance before the call; gap, with the
#' pit-stop laps left out, up to the call or, after Reveal, to the current lap).
pw_chart_data <- function(b, l, k, revealed, mode) {
  if (mode == "chance") {
    d <- l[lap <= b$ref_lap]
    return(list(mode = mode, pts = data.table(k_ = d$lap, v = d$p, note = d$note), until = min(k, b$ref_lap), laps = range(l$lap),
                ymin = 0, ymax = 1, ticks = c(0, 0.25, 0.5, 0.75, 1), fmt = function(t) paste0(100 * t, "%"),
                refs = data.table(v = c(0.5, 0.25), colour = PW_COL[c("good", "warning")], label = c("box now", "marginal")),
                bands = NULL))
  }
  until <- if (revealed) k else min(k, b$ref_lap)
  a <- b$chaser_stop_lap; z <- b$comparison_lap - 1
  v <- ifelse(is.na(l$gap) | (l$lap >= a & l$lap <= z), NA_real_, -l$gap)
  pts <- data.table(k_ = l$lap, v = v, note = NA_character_)
  vals <- pts[!is.na(v) & k_ <= until, v]
  lo <- min(-2, floor(min(c(vals, 0)))); hi <- max(2, ceiling(max(c(vals, 0))))
  stp <- if (hi - lo > 8) 2 else 1
  list(mode = mode, pts = pts, until = until, laps = range(l$lap), ymin = lo, ymax = hi, ticks = seq(ceiling(lo / stp) * stp, hi, by = stp),
       fmt = function(t) paste0(ifelse(t > 0, "+", ""), t),
       refs = data.table(v = 0, colour = PW_COL[["muted"]], label = "level"),
       bands = if (revealed && k >= a) data.table(a = a, b = min(z, k)) else NULL)
}

pw_chart_plot <- function(d, b, k) {
  lo <- d$laps[1]; hi <- d$laps[2]
  every <- ceiling((hi - lo + 1) / 12)
  clamp <- function(v) pmax(d$ymin, pmin(d$ymax, v))
  shown <- d$pts[k_ <= d$until & !is.na(v)]
  # A line broken where a lap has no value.
  path <- d$pts[k_ <= d$until][, run := cumsum(is.na(v))][!is.na(v)]
  p <- ggplot() +
    geom_hline(yintercept = d$ticks, colour = PW_COL[["grid"]], linewidth = 0.45)
  if (!is.null(d$bands))
    p <- p + annotate("rect", xmin = d$bands$a - 0.5, xmax = d$bands$b + 0.5, ymin = d$ymin, ymax = d$ymax, fill = PW_COL[["soft"]]) +
      annotate("text", x = (d$bands$a + d$bands$b) / 2, y = d$ymax, vjust = 1.6, label = "pit stops", colour = PW_COL[["muted"]], size = 3.1)
  p <- p + geom_hline(data = d$refs, aes(yintercept = v), colour = d$refs$colour, linetype = "22", linewidth = 0.5) +
    geom_text(data = d$refs, aes(x = hi, y = v, label = label), colour = d$refs$colour, hjust = -0.12, fontface = "bold", size = 3.1) +
    annotate("segment", x = b$ref_lap, xend = b$ref_lap, y = d$ymin, yend = d$ymax, colour = PW_COL[["accent"]],
             linetype = "13", linewidth = 0.45, alpha = 0.7)
  if (nrow(path))
    p <- p + geom_path(data = path, aes(k_, clamp(v), group = run), colour = PW_COL[["chaser"]], linewidth = 1.1,
                       linejoin = "round", lineend = "round")
  if (nrow(shown))
    p <- p + geom_point(data = shown[k_ != k], aes(k_, clamp(v)), shape = 21, size = 1.9, stroke = 0.4,
                        fill = PW_COL[["chaser"]], colour = PW_COL[["card"]]) +
      geom_point(data = shown[k_ == k], aes(k_, clamp(v)), shape = 21, size = 4.2, stroke = 1.3,
                 fill = PW_COL[["text"]], colour = PW_COL[["card"]])
  p + annotate("segment", x = k, xend = k, y = d$ymin, yend = d$ymax, colour = PW_COL[["text"]], linewidth = 0.4, alpha = 0.25) +
    scale_x_continuous(NULL, breaks = seq(lo, hi, by = every), expand = expansion(add = 0)) +
    scale_y_continuous(NULL, breaks = d$ticks, labels = d$fmt, expand = expansion(add = 0)) +
    coord_cartesian(xlim = c(lo, hi), ylim = c(d$ymin, d$ymax), clip = "off") +
    theme_minimal(base_size = 12) +
    theme(panel.grid = element_blank(), axis.text = element_text(colour = PW_COL[["muted"]], size = 10.5),
          plot.margin = margin(12, 70, 4, 6))
}
