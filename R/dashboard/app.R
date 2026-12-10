# app.R: the undercut dashboard. One Shiny app, three tabs (issue #79):
#
#   Pit Wall  replays the real 2025 pit battles lap by lap (R/pitwall, the frozen final_v1);
#   What-if   moves the gap, the rival's response and the race situation (R/explorer/model.R);
#   Accuracy  shows the saved locked scores for 2025 and 2026 (after Aiden's PR #73).
#
# Run from the repository root:
#   Rscript -e "shiny::runApp('R/dashboard', launch.browser = TRUE)"
#
# Start-up refits the What-if models on the 2018-2023 training races (about two seconds).
# Nothing here scores a held-out season: Pit Wall is the prebuilt offline page, which shows
# one battle's result only after Reveal, and Accuracy reads only the committed locked files.

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(ggplot2)
})
source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "explorer", "model.R")))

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
.tab-content > .tab-pane.pitwall-pane { padding: 0; max-width: none; }
.pitwall-frame { width:100%; height:calc(100vh - 59px); border:0; display:block; }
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
$(document).on('shown.bs.tab', 'a[data-value=\"pitwall\"]', function() {
  var f = document.getElementById('pitwall-frame'); if (f) f.focus();
});
"

# ------------------------------------------------------------------------------ What-if
EX <- build_explorer()
DEFAULT_OUTCOME <- "success_common_h3"
RANGES <- EX[[DEFAULT_OUTCOME]]$ranges
# The report's bootstrap ranges for the plain pair (R/05_bootstrap.R), shown when the
# inputs match one of its grid points. Training races only.
BOOT_FILE <- file.path(ROOT, "R", "output", "app", "window_grid.csv")
BOOT <- if (file.exists(BOOT_FILE)) fread(BOOT_FILE) else data.table()
# The model pools a 2-lap and a 3-lap wait into one group, so the switch offers two choices.
RESPONSES <- c("Next lap" = 1, "2-3 laps later" = 2)
WEAK_INPUTS <- FEATURES[evidence == "weak", column]

#' Where a feature's slider starts: the plain-pair value on the slider's step.
slider_plain <- function(col, outcome = DEFAULT_OUTCOME) {
  step <- FEATURES[column == col, step]
  round(EX[[outcome]]$ranges[column == col]$plain / step) * step
}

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

feature_slider <- function(col) {
  f <- FEATURES[column == col]; r <- RANGES[column == col]
  nice_slider(col, r$min, r$max, slider_plain(col), f$step, weak = f$evidence == "weak", help = f$help)
}

seg <- function(id, choices, selected = choices[[1]], inline = FALSE)
  div(class = paste("seg", if (inline) "inline"), radioButtons(id, NULL, choices = choices, selected = selected, inline = TRUE))

whatif_ui <- nav_panel("What-if", value = "whatif",
  layout_columns(col_widths = c(4, 8),
    card(class = "align-self-start", card_body(
      nice_slider("gap", 0.1, 6, 1, 0.05),
      div(class = "ctl", div(class = "ctl-head", span(class = "ctl-name", "Rival pits")), seg("response", RESPONSES, 1)),
      feature_slider("recent_pace_diff_sec"),
      tags$details(class = "more",
        tags$summary("More conditions"),
        p(class = "hint", "Weak evidence: past races don't confirm these. Read any change as a guess."),
        lapply(WEAK_INPUTS, feature_slider),
        actionButton("reset", "Reset to a typical pit cycle", class = "btn-reset")),
      tags$details(class = "more",
        tags$summary("Model"),
        selectInput("model", "Model", choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS), width = "100%"),
        selectInput("outcome", "What counts as sticking", choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES), width = "100%"))
    )),
    div(
      card(card_body(uiOutput("hero"))),
      card(card_body(uiOutput("curve_head"), plotOutput("curve", height = "340px"))),
      accordion(open = FALSE,
        accordion_panel("What moves it most from here?",
          p(class = "chart-sub", "Each input from its 10th to its 90th percentile in past races, the rest as set."),
          plotOutput("swings", height = "300px")),
        accordion_panel("About this model", uiOutput("about"))))
  ))

whatif_server <- function(input, output, session) {
  # A slider sits on its step, so its starting position is the plain-pair value rounded
  # (23.2 s for 23.192 s, say). At that position the exact plain-pair value is used, so
  # the starting screen gives the report's numbers.
  values <- reactive(setNames(lapply(FEATURES$column, function(col) {
    if (isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9))
      EX[[input$outcome]]$ranges[column == col]$plain else input[[col]]
  }), FEATURES$column))
  group <- reactive(delay_group_of(input$response))

  observeEvent(input$reset, {
    for (col in FEATURES$column) updateSliderInput(session, col, value = slider_plain(col, input$outcome))
  })
  observeEvent(input$outcome, {
    r <- EX[[input$outcome]]$ranges
    for (col in FEATURES$column)
      updateSliderInput(session, col, min = r[column == col]$min, max = r[column == col]$max, value = slider_plain(col, input$outcome))
  }, ignoreInit = TRUE)

  point <- reactive(scenario_point(EX, input$outcome, input$model, input$gap, group(), values()))
  curves <- reactive({
    gs <- comparison_groups(input$outcome, group())
    lapply(setNames(gs, gs), function(g) scenario_curve(EX, input$outcome, input$model, g, values()))
  })
  plain_curve <- reactive(scenario_curve(EX, input$outcome, input$model, group()))
  is_plain <- reactive(all(vapply(FEATURES$column, function(col)
    isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9), logical(1))))

  output$hero <- renderUI({
    pt <- point(); g <- group()
    s <- EX[[input$outcome]]$support[delay_group == g]
    obs <- observed_near(EX, input$outcome, input$gap, g)
    chips <- list()
    chip <- function(cls, text, tip) span(class = paste("chip", cls), title = tip, text)
    if (input$gap < s$lo || input$gap > s$hi)
      chips <- c(chips, list(chip("warn", "Beyond past gaps", sprintf(
        "No training pair had a gap below %.2f s or above %.2f s with this response, so this is an extrapolation.", s$lo, s$hi))))
    used <- EX[[input$outcome]]$models[[input$model]]$spec$numeric
    outside <- FEATURES[column %in% used & vapply(column, function(col) {
      r <- EX[[input$outcome]]$ranges[column == col]; v <- values()[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1)), label]
    if (length(outside))
      chips <- c(chips, list(chip("warn", "Unusual setting", paste0("Outside 90% of training pairs: ", paste(outside, collapse = "; "), "."))))
    unsupported <- FALSE
    if (input$model == "baseline_gap_v1") {
      chips <- c(chips, list(chip("flat", "Gap only: conditions ignored", "The gap-only model ignores the race situation sliders.")))
    } else {
      nn <- nearest_pair(EX, input$outcome, input$model, input$gap, values())
      if (nn$distance > nn$limit) {
        unsupported <- TRUE
        chips <- c(chips, list(chip("bad", "Unlike any past pit cycle", paste(
          "This combination of settings is unlike any past pit cycle (further from the nearest one than 99% of real cycles are),",
          "even if each slider on its own is in range. The model is guessing here."))))
      }
    }
    boot <- if (nrow(BOOT) && is_plain() && abs(input$gap * 10 - round(input$gap * 10)) < 1e-9)
      BOOT[model_id == input$model & outcome == input$outcome & delay_group == g & abs(gap_sec - input$gap) < 1e-9]
    kpi <- function(k, v, s = NULL, tip = NULL) div(class = "kpi", div(class = "k", span(class = if (!is.null(tip)) "has-tip", title = tip, k)),
                                                    div(class = "v", v), if (!is.null(s)) div(class = "s", s))
    second <- if (length(boot) && nrow(boot) == 1) {
      kpi("Report's range", paste(pct(boot$p_lo), "to", pct(boot$p_hi)), "1,000 resampled race sets",
          "The report's pointwise band: 1,000 refits on resampled sets of training races.")
    } else if (input$model != "baseline_gap_v1") {
      base <- scenario_point(EX, input$outcome, input$model, input$gap, g)$p
      d <- round(100 * (pt$p - base))
      kpi("vs a typical pit cycle", sprintf("%s%d pts", if (d > 0) "+" else "", d), "same gap and response")
    } else kpi("vs a typical pit cycle", "0 pts", "gap-only model")
    cv <- curves()[[g]]
    past <- if (obs$n) sprintf("%d of %d", obs$kept, obs$n) else "none"
    tagList(
      div(class = "eyebrow", sprintf("%.2f s behind · rival pits %s", input$gap,
                                     if (g == "d1") "next lap" else "2-3 laps later")),
      div(class = if (unsupported) "big unsupported" else "big", style = paste0("color:", GROUP_COLOUR[[g]]), pct(pt$p)),
      div(class = "big-sub", "chance the undercut sticks"),
      div(class = "chips", chips),
      div(class = "kpis",
        kpi("Likely range", paste(pct(pt$lo), "to", pct(pt$hi)), "fit uncertainty",
            paste("Approx. 95% fit interval (race SD fixed): the race SD is held at its estimate and its estimation uncertainty is omitted.",
                  "Not a prediction interval or a simultaneous band.")),
        second,
        kpi("Past races near this gap", past, "kept the place",
            sprintf("Gap %.1f to %.1f s, same response, 2018-2023: %d complete pairs%s; %d missing of %d total; %d races.",
                    max(obs$lo, 0), obs$hi, obs$n, if (obs$n) sprintf(" (%s kept the place)", pct(obs$kept / obs$n)) else "",
                    obs$missing, obs$total, obs$races)),
        kpi("Falls below 50% at", crossing_description(cv, "p50"), sprintf("below 25%% at %s", crossing_description(cv, "p25")))))
  })

  output$curve_head <- renderUI({
    cs <- curves(); g <- group()
    p50 <- crossing_description(cs[[g]], "p50")
    title <- if (grepl(" s$", p50)) sprintf("Worth it up to about %s behind", p50) else paste("Chance by gap:", p50, "for 50%")
    sub <- if (length(cs) == 1) "Primary outcome: measured from the later out-lap, so only the chosen response is shown."
           else "Bold line: the response you picked. Shading: likely range."
    tagList(h3(class = "chart-title", title), p(class = "chart-sub", sub))
  })

  plot_theme <- function(size = 15) theme_minimal(base_size = size) +
    theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = GRIDC), axis.title = element_text(colour = MUTED, size = size * 0.85),
          axis.text = element_text(colour = MUTED), legend.position = "top", legend.justification = "left",
          legend.text = element_text(colour = INK, size = size * 0.9), plot.margin = margin(4, 12, 4, 4))

  output$curve <- renderPlot({
    cs <- rbindlist(curves()); g <- group(); col <- GROUP_COLOUR[[g]]
    sel <- cs[delay_group == g]; pt <- point()
    cr <- attr(curves()[[g]], "crossings")
    marks <- data.table(x = cr, y = c(0.5, 0.25))[is.finite(x)]
    p <- ggplot() +
      geom_hline(yintercept = c(0.25, 0.5), colour = "#d4d4d8", linewidth = 0.4) +
      annotate("text", x = 6, y = c(0.5, 0.25), label = c("50%", "25%"), hjust = 1, vjust = -0.5, size = 3.6, colour = "#a1a1aa") +
      geom_ribbon(data = sel, aes(gap_sec, ymin = lo, ymax = hi), fill = col, alpha = 0.10) +
      geom_line(data = cs, aes(gap_sec, p, colour = delay_group, linewidth = delay_group == g), lineend = "round") +
      scale_linewidth_manual(values = c(`TRUE` = 2, `FALSE` = 0.7), guide = "none") +
      scale_colour_manual(values = GROUP_COLOUR, labels = GROUP_LABEL, name = NULL)
    if (!is_plain() && input$model != "baseline_gap_v1")
      p <- p + geom_line(data = plain_curve(), aes(gap_sec, p, linetype = "Typical pit cycle"), colour = col, linewidth = 0.6) +
        scale_linetype_manual(values = c("Typical pit cycle" = "22"), name = NULL)
    if (nrow(marks))
      p <- p + geom_point(data = marks, aes(x, y), shape = 21, size = 3, stroke = 1.2, colour = col, fill = "white")
    p + geom_point(aes(x = input$gap, y = pt$p), size = 6, colour = "white") +
      geom_point(aes(x = input$gap, y = pt$p), size = 4.2, colour = col) +
      annotate("text", x = input$gap, y = pt$p, label = pct(pt$p), vjust = -1.1, hjust = if (input$gap > 5) 1 else 0.3,
               fontface = "bold", colour = col, size = 5.2) +
      scale_x_continuous("Gap to the rival when you pit (s)", limits = c(0, 6), breaks = 0:6, expand = expansion(add = 0.05)) +
      scale_y_continuous(NULL, limits = c(0, 1.05), breaks = seq(0, 1, 0.25), labels = function(x) pct(x)) +
      guides(colour = guide_legend(order = 1, override.aes = list(linewidth = 1.4)), linetype = guide_legend(order = 2)) +
      plot_theme()
  }, res = 96)

  output$swings <- renderPlot({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (!nrow(sw)) return(ggplot() + annotate("text", 0, 0, label = "The gap-only model uses no other input.", colour = MUTED) + theme_void())
    sw[, label := SLIDER_STYLE$label[match(column, SLIDER_STYLE$column)]]
    sw[, label := ifelse(FEATURES[match(column, FEATURES$column), evidence] == "weak", paste0(label, " (weak)"), label)]
    sw <- sw[order(abs(p_high - p_low))]
    sw[, label := factor(label, levels = label)]
    up <- sw$p_high >= sw$p_low
    ggplot(sw, aes(y = label)) +
      geom_vline(xintercept = sw$p_now[1], colour = GROUP_COLOUR[[group()]], linewidth = 0.6) +
      geom_segment(aes(x = p_low, xend = p_high, yend = label), colour = ifelse(up, "#bbf7d0", "#fecaca"), linewidth = 6, lineend = "round") +
      geom_point(aes(x = p_high), colour = ifelse(up, "#15803d", "#b91c1c"), size = 3) +
      scale_x_continuous("Chance if only this input moves (dot: its 90th percentile)", labels = function(x) pct(x)) +
      labs(y = NULL) + plot_theme(14) + theme(panel.grid.major.x = element_line(colour = GRIDC), panel.grid.major.y = element_blank())
  }, res = 96)

  output$about <- renderUI({
    e <- EX[[input$outcome]]
    tagList(
      p(sprintf(paste(
        "A logistic regression with a separate starting level for each race, refitted here on %d pit cycles from %d races",
        "(2018 to 2023, the report's window). Pit Wall and Accuracy use the same model frozen on 2018 to 2024, so their",
        "chances can differ slightly. The chance is for a new race, averaging over how undercut-friendly races are.",
        "The likely range holds the race SD fixed and omits its estimation uncertainty; the report's bands use 1,000",
        "whole-race refits."), e$n_pairs, e$n_races)),
      p("Only the gap, the rival's response and recent pace hold up on seasons the model did not see. Cars between is held",
        "at none, as in the report. The model's chances run somewhat too extreme, and undercuts worked less often in 2022",
        "and 2023 (about 18% to 20%) than in 2018 to 2021 (about 26%)."),
      p("An association learnt from past races, not a promise: it cannot see tyre compounds, team orders or a later safety car."))
  })
  invisible(environment())   # the reactives, for the tests
}

# ------------------------------------------------------------------------------ Accuracy
# Reads only the committed locked results. Nothing is scored or fitted here.
ACC_OUTCOMES <- c("Primary" = "success_h3", "Common lap" = "success_common_h3")
ACC_SEASONS <- c(test = "2025", transfer = "2026")
ACC_SEASON_NAME <- c(test = "held-out test", transfer = "transfer check")

accuracy_paths <- function(root = ROOT) {
  locked <- function(split, file) file.path(root, "evaluation", "locked_results", split, file)
  list(scores = file.path(root, "R", "output", "locked", "heldout_scores.csv"),
       calibration = c(test = locked("test", "calibration.csv"), transfer = locked("transfer", "calibration.csv")),
       intervals = c(test = locked("test", "metric_intervals.csv"), transfer = locked("transfer", "metric_intervals.csv")),
       coverage = file.path(root, "R", "output", "coverage", "core_scope_races_by_split.csv"),
       training = file.path(root, "R", "output", "models", "fit_summary.csv"),
       tuning = file.path(root, "R", "output", "tuning", "tune_metrics.csv"),
       cv = file.path(root, "R", "output", "sensitivity", "season_cv.csv"),
       cv_seasons = file.path(root, "R", "output", "sensitivity", "season_cv_by_season.csv"))
}

accuracy_load <- function(root = ROOT) {
  p <- accuracy_paths(root)
  read <- function(f) if (file.exists(f)) fread(f) else data.table()
  by_split <- function(files) rbindlist(lapply(names(files), function(s) { x <- read(files[[s]]); if (nrow(x)) x[, split := s]; x }), fill = TRUE)
  list(scores = read(p$scores), calibration = by_split(p$calibration), intervals = by_split(p$intervals),
       coverage = read(p$coverage), training = read(p$training), tuning = read(p$tuning),
       cv = read(p$cv), cv_seasons = read(p$cv_seasons))
}

ACC <- accuracy_load()

#' The final model against the gap-only baseline on one season and outcome, from the saved
#' scores. NULL unless both were scored on the same pairs.
accuracy_compare <- function(acc, oc, sp) {
  s <- acc$scores[outcome == oc & split == sp]
  f <- s[model_id == "final_v1"]; b <- s[model_id == "baseline_gap_v1"]
  if (nrow(f) != 1 || nrow(b) != 1 || f$scored_pairs != b$scored_pairs) return(NULL)
  ci <- acc$intervals[model_id == "final_v1" & outcome == oc & split == sp & metric == "log_loss_minus_baseline"]
  list(final = f, base = b, ll_diff = f$log_loss - b$log_loss,
       ll_lo = if (nrow(ci)) ci$p_lo else NA_real_, ll_hi = if (nrow(ci)) ci$p_hi else NA_real_)
}

accuracy_ui <- nav_panel("Accuracy", value = "accuracy",
  div(style = "display:flex; justify-content:space-between; align-items:flex-end; gap:16px; flex-wrap:wrap",
      div(h2(class = "title", "Tested on races it never saw"),
          p(class = "subtitle", "Frozen before 2025, then scored once. Saved results only.")),
      seg("acc_outcome", ACC_OUTCOMES, "success_h3", inline = TRUE)),
  uiOutput("acc_timeline"),
  layout_columns(col_widths = c(6, 6), uiOutput("acc_test"), uiOutput("acc_transfer")),
  layout_columns(col_widths = c(7, 5),
    card(card_body(
      div(style = "display:flex; justify-content:space-between; align-items:flex-start; gap:10px",
          div(h3(class = "chart-title", "Predicted vs. happened"),
              p(class = "chart-sub", "Pairs grouped by predicted chance. Dot size: number of pairs.")),
          seg("acc_season", setNames(names(ACC_SEASONS), ACC_SEASONS), "test", inline = TRUE)),
      plotOutput("acc_calibration", height = "400px"))),
    card(card_body(uiOutput("acc_compare")))),
  accordion(open = FALSE,
    accordion_panel("Calibration groups", tableOutput("acc_bins")),
    accordion_panel("Check on the training seasons, 2018 to 2023", uiOutput("acc_cv_note"), tableOutput("acc_cv")),
    accordion_panel("Limits", tags$ul(
      tags$li("Pairs whose follow-up was interrupted or missing are left out, not counted as failures."),
      tags$li("High-chance groups hold few pairs, and pairs in one race share its conditions."),
      tags$li("Four 2026 Sepang pairs use pit-lane data from the same race."),
      tags$li("Teams chose when to pit: these are associations, not the effect of pitting.")))))

accuracy_server <- function(input, output, session, acc = ACC) {
  oc <- reactive(if (length(input$acc_outcome)) input$acc_outcome else "success_h3")

  output$acc_timeline <- renderUI({
    pairs_of <- function(n, r) if (length(n) == 1 && !is.na(n)) sprintf("%d pairs · %d races", n, r) else " "
    tr <- acc$training[model_id == "final_v1" & outcome == oc()]
    tu <- if (oc() == "success_h3") acc$tuning[model_id == "baseline_gap_v1"] else data.table()   # every candidate was scored on the same pairs
    sc <- function(s) acc$scores[model_id == "final_v1" & outcome == oc() & split == s]
    step <- function(cls, years, what, sub) div(class = paste("step", cls), tags$b(years), span(what), br(), span(sub))
    div(class = "timeline",
      step("", "2018-2023", "Train", pairs_of(tr$pairs, tr$races)),
      step("", "2024", "Tune and choose", pairs_of(tu$scored_pairs, tu$scored_races)),
      div(class = "freeze", "❄ Frozen"),
      step("eval", "2025", "Held-out test", pairs_of(sc("test")$scored_pairs, sc("test")$scored_races)),
      step("eval", "2026", "Transfer check", pairs_of(sc("transfer")$scored_pairs, sc("transfer")$scored_races)))
  })

  season_tile <- function(sp) renderUI({
    x <- acc$scores[model_id == "final_v1" & outcome == oc() & split == sp]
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
  })
  output$acc_test <- season_tile("test")
  output$acc_transfer <- season_tile("transfer")

  bins <- reactive({
    s <- if (length(input$acc_season)) input$acc_season else "test"
    acc$calibration[model_id == "final_v1" & outcome == oc() & split == s & n > 0]
  })
  output$acc_calibration <- renderPlot({
    x <- bins()
    validate(need(nrow(x) > 0, "Saved calibration results unavailable."))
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
  }, res = 96, alt = "Predicted chance against how often the undercut happened, by group, with a dashed perfect-calibration line.")

  output$acc_compare <- renderUI({
    s <- if (length(input$acc_season)) input$acc_season else "test"
    cmp <- accuracy_compare(acc, oc(), s)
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
      p(class = "chart-sub", sprintf("%s, same %d pairs. Lower is better.", ACC_SEASONS[[s]], f$scored_pairs)),
      div(class = "cmp",
        div(class = "h", ""), div(class = "h", style = "color:#2563eb", "Final"), div(class = "h", "Gap only"),
        row("Log loss", sprintf("%.3f", f$log_loss), sprintf("%.3f", b$log_loss), "Penalises confident misses most."),
        row("Brier score", sprintf("%.3f", f$brier), sprintf("%.3f", b$brier), "Mean squared error of the chance."),
        row("Off by", pts(f$calibration_bias), pts(b$calibration_bias), "Average predicted minus happened.")),
      div(style = "margin-top:18px", verdict),
      if (is.finite(cmp$ll_lo)) p(class = "foot", sprintf("Log-loss difference %+.3f (95%% paired interval %+.3f to %+.3f, %s race resamples).",
                                                         cmp$ll_diff, cmp$ll_lo, cmp$ll_hi, format(2000, big.mark = ","))))
  })

  output$acc_bins <- renderTable({
    x <- bins()
    validate(need(nrow(x) > 0, "Saved calibration results unavailable."))
    data.frame(Group = sprintf("%d%% to %d%%", 20 * (x$bin - 1), 20 * x$bin), Predicted = pct1(x$mean_prediction),
               Happened = pct1(x$observed_rate), Pairs = x$n, Races = x$races)
  }, striped = FALSE, hover = TRUE)

  output$acc_cv_note <- renderUI({
    x <- acc$cv[model_id == "final_v1" & outcome == oc()]
    if (nrow(x) != 1) return(NULL)
    p(class = "chart-sub", sprintf(paste("Each season left out of the fit in turn (%d pairs, %d races). Final minus gap-only log loss",
                                         "%+.3f, 95%% race-bootstrap interval %+.3f to %+.3f."), x$pairs, x$races,
                                   x$log_loss_minus_baseline, x$diff_lo, x$diff_hi))
  })
  output$acc_cv <- renderTable({
    x <- acc$cv_seasons[outcome == oc()]
    validate(need(nrow(x) > 0, "Unavailable."))
    data.frame(Season = as.character(x$held_out_season), Pairs = x$pairs, Races = x$races,
               `Gap only` = sprintf("%.3f", x$baseline_gap_v1), Final = sprintf("%.3f", x$final_v1),
               Difference = sprintf("%+.3f", x$final_v1 - x$baseline_gap_v1), check.names = FALSE)
  }, hover = TRUE)
}

# ------------------------------------------------------------------------------ Pit Wall
# The tab shows the same offline page used in class (R/pitwall/pit_wall_assistant.html).
PITWALL_DIR <- file.path(ROOT, "R", "pitwall")
addResourcePath("pitwall", PITWALL_DIR)
pitwall_ui <- nav_panel("Pit Wall", value = "pitwall", class = "pitwall-pane",
  tags$iframe(id = "pitwall-frame", class = "pitwall-frame", src = "pitwall/pit_wall_assistant.html?embed=1",
              title = "Pit Wall: real 2025 pit battles"))

# ------------------------------------------------------------------------------ app
ui <- page_navbar(
  title = span(span(class = "mark"), "Undercut"), id = "tab", theme = THEME, window_title = "Undercut", fillable = FALSE,
  header = tags$head(tags$style(HTML(STYLE)), tags$script(HTML(SCRIPT))),
  pitwall_ui, whatif_ui, accuracy_ui,
  nav_spacer(),
  nav_item(span(class = "fit-chip", title = paste(
    "final_v1 was chosen on 2024 and frozen before any 2025 race was scored (refitted on 2018 to 2024).",
    "What-if refits the same model on 2018 to 2023, the report's window."), "final_v1 · frozen before 2025")))

server <- function(input, output, session) {
  wi <- whatif_server(input, output, session)
  accuracy_server(input, output, session)
}

shinyApp(ui, server)
