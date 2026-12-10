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
#
# Look: after financial apps (Robinhood, Fey, Origin, Wealthsimple, Mercury on Mobbin):
# Geist type, big numbers in a light weight, small tracked mono labels, thin line charts
# with a soft area and the axis on the right, hairline rows instead of boxes. Charts are
# drawn in the browser by www/charts.js from a JSON spec; fonts are in www/fonts (SIL OFL).

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
})
source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "explorer", "model.R")))

# ------------------------------------------------------------------------------ look
INK <- "#0b0b0c"; OTHER <- "#9a9a96"
GROUP_LABEL <- c(d1 = "Rival pits next lap", d23 = "Rival pits 2-3 laps later")

pct <- function(p, digits = 0) ifelse(is.na(p), "n/a", paste0(formatC(100 * p, format = "f", digits = digits), "%"))
pct1 <- function(p) pct(p, 1)
pts <- function(x) sprintf("%+.1f pts", 100 * x)

THEME <- bs_theme(version = 5, bg = "#ffffff", fg = INK, primary = INK, secondary = "#6b6b6b",
                  base_font = font_collection("Geist", "system-ui", "-apple-system", "Segoe UI", "Helvetica", "Arial", "sans-serif"),
                  code_font = font_collection("Geist Mono", "ui-monospace", "SFMono-Regular", "Menlo", "monospace"),
                  font_scale = 1, "border-radius" = "10px")

STYLE <- "
@font-face { font-family:'Geist'; src:url('fonts/Geist-Variable.woff2') format('woff2-variations'), url('fonts/Geist-Variable.woff2') format('woff2'); font-weight:100 900; font-display:swap; }
@font-face { font-family:'Geist Mono'; src:url('fonts/GeistMono-Variable.woff2') format('woff2-variations'), url('fonts/GeistMono-Variable.woff2') format('woff2'); font-weight:100 900; font-display:swap; }
:root { --bg:#fff; --panel:#f7f7f5; --ink:#0b0b0c; --ink2:#3a3a3a; --muted:#6b6b6b; --faint:#a3a3a0; --line:#ececea; --line2:#e2e2df;
        --est:#d9d9d5; --up:#0f9f6e; --down:#e5484d; --warn:#c2780a;
        --mono:'Geist Mono', ui-monospace, SFMono-Regular, Menlo, monospace; }
body { background:var(--bg); color:var(--ink); font-family:'Geist', system-ui, sans-serif; -webkit-font-smoothing:antialiased; font-feature-settings:'ss01'; }
.mono, .lbl { font-family:var(--mono); }
.lbl { font-size:11px; letter-spacing:.08em; text-transform:uppercase; color:var(--muted); font-weight:500; }
.num { font-variant-numeric:tabular-nums; }

/* navbar */
.navbar { background:var(--bg) !important; border-bottom:1px solid var(--line); padding:0 8px; min-height:56px; }
.navbar-brand { font-weight:600; font-size:17px; letter-spacing:-0.02em; display:flex; align-items:center; gap:10px; }
.navbar-brand .tag { font-family:var(--mono); font-size:10.5px; letter-spacing:.08em; color:var(--muted); font-weight:500; border:1px solid var(--line2); border-radius:4px; padding:1px 6px; }
.navbar .nav-link { color:var(--muted) !important; font-weight:500; font-size:14.5px; padding:17px 14px !important; border-bottom:2px solid transparent; }
.navbar .nav-link:hover { color:var(--ink) !important; }
.navbar .nav-link.active { color:var(--ink) !important; border-bottom-color:var(--ink); }
.fit { font-family:var(--mono); font-size:11px; letter-spacing:.06em; text-transform:uppercase; color:var(--muted); cursor:help; white-space:nowrap; display:flex; align-items:center; gap:8px; }
.fit i { width:6px; height:6px; border-radius:50%; background:var(--up); display:inline-block; box-shadow:0 0 0 3px rgba(15,159,110,.15); }
.tab-content > .tab-pane { padding:28px 32px 48px; max-width:1360px; margin:0 auto; }
.tab-content > .tab-pane.pitwall-pane { padding:0; max-width:none; }
.pitwall-frame { width:100%; height:calc(100vh - 57px); border:0; display:block; }

/* big numbers */
.big { font-size:84px; font-weight:400; letter-spacing:-0.045em; line-height:.95; font-variant-numeric:tabular-nums; margin:10px 0 12px; }
.big .unit, .mid .unit { color:var(--faint); font-weight:300; }
.big .unit { font-size:.5em; margin-left:4px; vertical-align:.62em; }
.big.unsupported { color:var(--faint); }
.mid { font-size:46px; font-weight:400; letter-spacing:-0.035em; line-height:1; font-variant-numeric:tabular-nums; }
.mid .unit { font-size:.5em; margin-left:3px; vertical-align:.55em; }
.delta { font-size:14.5px; font-weight:500; display:flex; align-items:center; gap:6px; flex-wrap:wrap; }
.delta.up { color:var(--up); } .delta.down { color:var(--down); } .delta.flat { color:var(--muted); }
.delta .ctx { color:var(--muted); font-weight:400; }
.ctxline { color:var(--muted); font-size:14px; margin-top:6px; }
.notes { display:flex; gap:16px; flex-wrap:wrap; margin-top:14px; min-height:2px; }
.note { font-size:13px; color:var(--ink2); cursor:help; display:inline-flex; align-items:center; gap:7px; }
.note::before { content:''; width:7px; height:7px; border-radius:50%; background:var(--faint); }
.note.warn::before { background:var(--warn); } .note.bad::before { background:var(--down); }

/* key statistics: hairline columns */
.stats { display:grid; grid-template-columns:repeat(4, 1fr); border-top:1px solid var(--line); border-bottom:1px solid var(--line); margin-top:26px; }
.stat { padding:14px 18px 15px 0; }
.stat + .stat { padding-left:18px; border-left:1px solid var(--line); }
.stat .v { font-size:19px; font-weight:500; letter-spacing:-0.01em; margin-top:6px; font-variant-numeric:tabular-nums; }
.stat .s { font-size:12.5px; color:var(--faint); margin-top:2px; }
[title] { text-decoration:none; }
.tip { cursor:help; }

/* charts (www/charts.js) */
.fchart { width:100%; position:relative; }
.fchart svg { display:block; overflow:visible; }
.fchart .ax { font-family:var(--mono); font-size:11px; fill:var(--faint); }
.fchart .ax.leg { fill:var(--muted); }
.fchart .ax.ref { fill:var(--muted); }
.fchart .ax.val { fill:var(--muted); font-size:11.5px; } .fchart .ax.val.strong { fill:var(--ink); font-weight:600; }
.fchart .ax.dim { fill:var(--faint); font-size:10.5px; }
.fchart .ax.tipv { fill:var(--ink); font-size:12px; font-weight:600; }
.sec-head { display:flex; justify-content:space-between; align-items:flex-end; gap:16px; margin:34px 0 10px; flex-wrap:wrap; }
.sec-title { font-size:20px; font-weight:500; letter-spacing:-0.02em; margin:0; }
.sec-sub { color:var(--muted); font-size:14px; margin:3px 0 0; }

/* pills */
.seg .form-group { margin:0; }
.seg .shiny-options-group { display:inline-flex; gap:2px; background:var(--panel); border:1px solid var(--line); border-radius:999px; padding:3px; }
.seg .form-check, .seg label.radio-inline { margin:0 !important; padding:0 !important; }
.seg input[type=radio] { position:absolute; opacity:0; pointer-events:none; }
.seg label span { display:block; padding:5px 14px; border-radius:999px; cursor:pointer; color:var(--muted); font-size:13.5px; font-weight:500; white-space:nowrap; }
.seg input:checked + span { background:var(--ink); color:#fff; }
.seg.wide .shiny-options-group { display:flex; } .seg.wide .form-check, .seg.wide label.radio-inline { flex:1; } .seg.wide label span { text-align:center; }
.under-chart { display:flex; align-items:center; gap:14px; margin-top:12px; }

/* What-if layout: chart column + ticket */
.whatif { display:grid; grid-template-columns:minmax(0, 1fr) 340px; gap:56px; align-items:start; }
.ticket { position:sticky; top:20px; border:1px solid var(--line); border-radius:14px; padding:20px 20px 8px; background:var(--bg); }
.ticket-head { display:flex; justify-content:space-between; align-items:center; margin-bottom:18px; }
.ctl { margin-bottom:20px; }
.ctl-head { display:flex; justify-content:space-between; align-items:baseline; }
.ctl-name { font-size:14px; color:var(--ink2); }
.ctl-val { font-family:var(--mono); font-size:13.5px; font-weight:500; font-variant-numeric:tabular-nums; }
.ctl .form-group { margin:0; }
.ctl-ends { display:flex; justify-content:space-between; font-family:var(--mono); font-size:10.5px; letter-spacing:.04em; text-transform:uppercase; color:var(--faint); margin-top:0; }
.irs--shiny { height:28px; }
.irs--shiny .irs-single, .irs--shiny .irs-min, .irs--shiny .irs-max, .irs--shiny .irs-grid, .irs--shiny .irs-from, .irs--shiny .irs-to { display:none !important; }
.irs--shiny .irs-line { top:13px !important; height:2px !important; background:var(--line2) !important; border:none !important; border-radius:1px; }
.irs--shiny .irs-bar { top:13px !important; height:2px !important; background:var(--ink) !important; border:none !important; }
.irs--shiny .irs-handle { top:6px !important; width:16px !important; height:16px !important; border:1px solid var(--line2) !important; background:#fff !important; box-shadow:0 1px 3px rgba(0,0,0,.18) !important; }
.irs--shiny .irs-handle:hover, .irs--shiny .irs-handle.state_hover { border-color:var(--ink) !important; }
.weak { font-family:var(--mono); font-size:9.5px; letter-spacing:.08em; text-transform:uppercase; color:var(--faint); margin-left:6px; vertical-align:1px; }
details.row-d { border-top:1px solid var(--line); }
details.row-d > summary { cursor:pointer; list-style:none; display:flex; justify-content:space-between; align-items:center; padding:14px 0; font-size:14.5px; font-weight:500; }
details.row-d > summary::-webkit-details-marker { display:none; }
details.row-d > summary .side { font-family:var(--mono); font-size:11px; letter-spacing:.06em; text-transform:uppercase; color:var(--faint); font-weight:400; margin-left:auto; margin-right:14px; }
details.row-d > summary::after { content:'+'; color:var(--muted); font-size:18px; font-weight:300; width:14px; text-align:center; }
details.row-d[open] > summary::after { content:'\\2212'; }
details.row-d .body { padding:0 0 18px; }
details.row-d .hint { font-size:13px; color:var(--muted); margin:0 0 16px; }
.ticket details.row-d:last-of-type { border-bottom:0; }
.btn-reset { width:100%; border-radius:999px; border:1px solid var(--line2); background:var(--bg); font-weight:500; font-size:13.5px; padding:7px; color:var(--ink); }
.btn-reset:hover { background:var(--panel); }
.ticket .form-select, .ticket .form-control { border-color:var(--line2); font-size:14px; }
.ticket .control-label { font-size:13px; color:var(--muted); }
.main-details { margin-top:34px; border-bottom:1px solid var(--line); }
.main-details p { color:var(--ink2); font-size:14.5px; max-width:760px; }

/* swings: what moves it most */
.swing { display:grid; grid-template-columns:220px 1fr 112px; gap:18px; align-items:center; padding:9px 0; border-top:1px solid var(--line); font-size:14px; }
.swing:first-of-type { border-top:0; }
.swing .track { position:relative; height:18px; }
.swing .track::before { content:''; position:absolute; left:0; right:0; top:8.5px; height:1px; background:var(--line); }
.swing .rng { position:absolute; top:7px; height:4px; border-radius:2px; }
.swing .rng.up { background:var(--up); opacity:.55; } .swing .rng.down { background:var(--down); opacity:.55; }
.swing .now { position:absolute; top:1px; width:1px; height:16px; background:var(--ink); }
.swing .vals { font-family:var(--mono); font-size:12.5px; text-align:right; color:var(--muted); font-variant-numeric:tabular-nums; }
.swing .vals b { font-weight:500; } .swing .vals b.up { color:var(--up); } .swing .vals b.down { color:var(--down); }

/* Accuracy */
h2.page { font-size:34px; font-weight:500; letter-spacing:-0.03em; margin:8px 0 0; }
.acc-head { display:flex; justify-content:space-between; align-items:flex-end; gap:16px; flex-wrap:wrap; }
.timeline { display:grid; grid-template-columns:1fr 1fr auto 1fr 1fr; margin:30px 0 8px; }
.step { border-top:1px solid var(--line2); padding:12px 16px 0 0; }
.step .y { font-family:var(--mono); font-size:12px; color:var(--muted); letter-spacing:.04em; }
.step .w { font-size:15px; font-weight:500; margin-top:4px; }
.step .n { font-family:var(--mono); font-size:11.5px; color:var(--faint); margin-top:2px; }
.step.eval { border-top:2px solid var(--ink); margin-top:-1px; }
.freeze { align-self:start; font-family:var(--mono); font-size:10.5px; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); padding:0 18px; margin-top:-8px; display:flex; flex-direction:column; align-items:center; gap:6px; }
.freeze::before { content:''; width:1px; height:22px; background:var(--ink); }
.seasons { display:grid; grid-template-columns:1fr 1fr; margin-top:30px; border-top:1px solid var(--line); }
.season { padding:22px 28px 22px 0; }
.season + .season { padding-left:28px; border-left:1px solid var(--line); }
.season .pair { display:flex; gap:44px; margin:16px 0 12px; align-items:flex-end; }
.season .pair .k { font-size:13px; color:var(--muted); margin-top:8px; }
.season .mid.pred { color:var(--faint); }
.season .meta { font-family:var(--mono); font-size:11px; letter-spacing:.06em; text-transform:uppercase; color:var(--faint); margin-top:10px; }
.two { display:grid; grid-template-columns:minmax(0, 1.35fr) minmax(0, 1fr); gap:56px; margin-top:12px; border-top:1px solid var(--line); padding-top:26px; }
table.ft { width:100%; border-collapse:collapse; font-size:14.5px; margin-top:14px; }
table.ft th { font-family:var(--mono); font-size:10.5px; letter-spacing:.08em; text-transform:uppercase; color:var(--faint); font-weight:500; text-align:right; padding:0 0 10px; border-bottom:1px solid var(--line); }
table.ft th:first-child, table.ft td:first-child { text-align:left; }
table.ft td { padding:13px 0; border-bottom:1px solid var(--line); text-align:right; font-family:var(--mono); font-size:14px; font-variant-numeric:tabular-nums; }
table.ft td:first-child { font-family:'Geist', system-ui, sans-serif; color:var(--ink2); }
table.ft td.fin { color:var(--ink); font-weight:500; } table.ft td.base { color:var(--muted); }
table.ft td.up { color:var(--up); } table.ft td.down { color:var(--down); }
.verdict { display:flex; align-items:center; gap:8px; font-size:14.5px; font-weight:500; margin-top:18px; cursor:help; }
.verdict::before { content:''; width:7px; height:7px; border-radius:50%; background:var(--faint); }
.verdict.up::before { background:var(--up); } .verdict.down::before { background:var(--down); }
.foot { color:var(--faint); font-size:12.5px; margin-top:8px; }
.disclose { margin-top:34px; border-bottom:1px solid var(--line); }
.disclose table.table { font-size:13.5px; font-variant-numeric:tabular-nums; --bs-table-hover-bg:var(--panel); }
.disclose table.table th { font-family:var(--mono); font-size:10.5px; letter-spacing:.06em; text-transform:uppercase; color:var(--faint); font-weight:500; }
.disclose table.table td, .disclose table.table th { border-color:var(--line); }
.disclose ul { color:var(--ink2); font-size:14.5px; padding-left:18px; } .disclose li { margin:4px 0; }
@media (max-width: 980px) { .whatif, .two, .seasons { grid-template-columns:1fr; } .ticket { position:static; } .stats { grid-template-columns:1fr 1fr; } }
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

lbl <- function(...) div(class = "lbl", ...)

#' A large number with its unit muted, as banking apps show balances. The full text
#' is kept in aria-label for screen readers.
big_number <- function(p, cls = "big", digits = 0) {
  txt <- pct(p, digits)
  div(class = cls, `aria-label` = txt, if (is.na(p)) "n/a" else HTML(sprintf('%s<span class="unit">%%</span>', sub("%$", "", txt))))
}

#' A chart the browser draws (www/charts.js) from a JSON spec.
fchart <- function(kind, spec, height) {
  div(class = "fchart", style = sprintf("height:%dpx", height), `data-kind` = kind,
      `data-spec` = as.character(jsonlite::toJSON(spec, auto_unbox = TRUE, digits = 5, null = "null")))
}

details_row <- function(title, ..., side = NULL, open = FALSE)
  tags$details(class = "row-d", open = if (open) NA, tags$summary(span(title), if (!is.null(side)) span(class = "side", side)), div(class = "body", ...))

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

seg <- function(id, choices, selected = choices[[1]], wide = FALSE)
  div(class = paste("seg", if (wide) "wide"), radioButtons(id, NULL, choices = choices, selected = selected, inline = TRUE))

whatif_ui <- nav_panel("What-if", value = "whatif",
  div(class = "whatif",
    div(
      uiOutput("hero"),
      div(class = "sec-head", uiOutput("curve_head")),
      uiOutput("curve"),
      div(class = "under-chart", lbl("Rival pits"), seg("response", RESPONSES, 1)),
      div(class = "main-details",
        details_row("What moves it most from here", side = "10th to 90th percentile",
          p(class = "hint", style = "color:var(--muted); font-size:13.5px",
            "Each input from its 10th to its 90th percentile in past races, the rest as set. The tick is the chance now."),
          uiOutput("swings")),
        details_row("About this model", uiOutput("about")))),
    div(class = "ticket",
      div(class = "ticket-head", lbl("Scenario"), span(class = "lbl", style = "color:var(--faint)", "2018-2023 fit")),
      nice_slider("gap", 0.1, 6, 1, 0.05),
      feature_slider("recent_pace_diff_sec"),
      details_row("More conditions", side = "5 weak",
        p(class = "hint", "Past races don't confirm these. Read any change as a guess."),
        lapply(WEAK_INPUTS, feature_slider),
        actionButton("reset", "Reset to a typical pit cycle", class = "btn-reset")),
      details_row("Model",
        selectInput("model", "Model", choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS), width = "100%"),
        selectInput("outcome", "What counts as sticking", choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES), width = "100%")))))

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
  # The report's pointwise band, when the inputs sit on one of its grid points.
  boot <- reactive({
    if (!nrow(BOOT) || !is_plain() || abs(input$gap * 10 - round(input$gap * 10)) > 1e-9) return(NULL)
    b <- BOOT[model_id == input$model & outcome == input$outcome & delay_group == group() & abs(gap_sec - input$gap) < 1e-9]
    if (nrow(b) == 1) b else NULL
  })

  output$hero <- renderUI({
    pt <- point(); g <- group()
    s <- EX[[input$outcome]]$support[delay_group == g]
    obs <- observed_near(EX, input$outcome, input$gap, g)
    note <- function(cls, text, tip) span(class = paste("note", cls), title = tip, text)
    notes <- list()
    if (input$gap < s$lo || input$gap > s$hi)
      notes <- c(notes, list(note("warn", "Beyond past gaps", sprintf(
        "No training pair had a gap below %.2f s or above %.2f s with this response, so this is an extrapolation.", s$lo, s$hi))))
    used <- EX[[input$outcome]]$models[[input$model]]$spec$numeric
    outside <- FEATURES[column %in% used & vapply(column, function(col) {
      r <- EX[[input$outcome]]$ranges[column == col]; v <- values()[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1)), label]
    if (length(outside))
      notes <- c(notes, list(note("warn", "Unusual setting", paste0("Outside 90% of training pairs: ", paste(outside, collapse = "; "), "."))))
    unsupported <- FALSE
    if (input$model == "baseline_gap_v1") {
      notes <- c(notes, list(note("", "Gap only: conditions ignored", "The gap-only model ignores the race situation sliders.")))
    } else {
      nn <- nearest_pair(EX, input$outcome, input$model, input$gap, values())
      if (nn$distance > nn$limit) {
        unsupported <- TRUE
        notes <- c(notes, list(note("bad", "Unlike any past pit cycle: the model is guessing", paste(
          "This combination of settings is unlike any past pit cycle (further from the nearest one than 99% of real cycles are),",
          "even if each slider on its own is in range."))))
      }
    }
    b <- boot()
    delta <- if (!is.null(b)) {
      div(class = "delta flat", span(class = "tip", title = "The report's pointwise band: 1,000 refits on resampled sets of training races.",
                                     sprintf("Report's range %s to %s", pct(b$p_lo), pct(b$p_hi))),
          span(class = "ctx", "· 1,000 resampled race sets"))
    } else if (input$model != "baseline_gap_v1") {
      base <- scenario_point(EX, input$outcome, input$model, input$gap, g)$p
      d <- round(100 * (pt$p - base))
      div(class = paste("delta", if (d > 0) "up" else if (d < 0) "down" else "flat"),
          span(sprintf("%s %d pts", if (d > 0) "▲" else if (d < 0) "▼" else "–", abs(d))),
          span(class = "ctx", "vs a typical pit cycle at this gap"))
    } else div(class = "delta flat", span(class = "ctx", "Gap-only model: same at every setting"))
    cv <- curves()[[g]]
    stat <- function(k, v, s = NULL, tip = NULL) div(class = "stat", div(class = "lbl", span(class = if (!is.null(tip)) "tip", title = tip, k)),
                                                     div(class = "v", v), if (!is.null(s)) div(class = "s", s))
    past <- if (obs$n) sprintf("%d of %d", obs$kept, obs$n) else "none"
    tagList(
      lbl("Chance the undercut sticks"),
      big_number(pt$p, if (unsupported) "big unsupported" else "big"),
      delta,
      div(class = "ctxline", sprintf("%.2f s behind · rival pits %s", input$gap, if (g == "d1") "next lap" else "2-3 laps later")),
      div(class = "notes", notes),
      div(class = "stats",
        stat("Likely range", paste(pct(pt$lo), "–", pct(pt$hi)), "fit uncertainty",
             paste("Approx. 95% fit interval (race SD fixed): the race SD is held at its estimate and its estimation uncertainty is omitted.",
                   "Not a prediction interval or a simultaneous band.")),
        stat("Past races near here", past, "kept the place",
             sprintf("Gap %.1f to %.1f s, same response, 2018-2023: %d complete pairs%s; %d missing of %d total; %d races.",
                     max(obs$lo, 0), obs$hi, obs$n, if (obs$n) sprintf(" (%s kept the place)", pct(obs$kept / obs$n)) else "",
                     obs$missing, obs$total, obs$races)),
        stat("Below 50% from", crossing_description(cv, "p50"), "gap to the rival"),
        stat("Below 25% from", crossing_description(cv, "p25"), "gap to the rival")))
  })

  output$curve_head <- renderUI({
    cs <- curves(); g <- group()
    p50 <- crossing_description(cs[[g]], "p50")
    title <- if (grepl(" s$", p50)) sprintf("Worth it up to about %s behind", p50) else paste("Chance by gap:", p50, "for 50%")
    sub <- if (length(cs) == 1) "Primary outcome: measured from the later out-lap, so only the chosen response is shown."
           else "Chance against the gap when you pit. Solid line: the response you picked; band: likely range."
    div(h3(class = "sec-title", title), p(class = "sec-sub", sub))
  })

  output$curve <- renderUI({
    cs <- curves(); g <- group(); pt <- point()
    series <- unname(lapply(names(cs), function(k) {
      x <- cs[[k]]
      list(x = x$gap_sec, p = x$p, lo = x$lo, hi = x$hi, color = if (k == g) INK else OTHER, bold = k == g, label = GROUP_LABEL[[k]])
    }))
    typical <- if (!is_plain() && input$model != "baseline_gap_v1") { pc <- plain_curve(); list(x = pc$gap_sec, p = pc$p) } else NULL
    fchart("curve", list(series = series, typical = typical, point = list(x = input$gap, p = pt$p),
                         refs = list(list(v = 0.5, label = "Even odds")), xmax = 6), 340)
  })

  output$swings <- renderUI({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (!nrow(sw)) return(p(class = "hint", "The gap-only model uses no other input."))
    sw <- sw[order(-abs(p_high - p_low))]
    lo <- max(0, floor(min(sw$p_low, sw$p_high, sw$p_now) * 10) / 10)
    hi <- min(1, ceiling(max(sw$p_low, sw$p_high, sw$p_now) * 10) / 10)
    X <- function(v) sprintf("%.2f%%", 100 * (v - lo) / max(hi - lo, 1e-9))
    tagList(lapply(seq_len(nrow(sw)), function(i) {
      r <- sw[i]; up <- r$p_high >= r$p_low; cls <- if (up) "up" else "down"
      weak <- FEATURES[column == r$column, evidence] == "weak"
      div(class = "swing",
        div(SLIDER_STYLE$label[match(r$column, SLIDER_STYLE$column)], if (weak) span(class = "weak", "weak")),
        div(class = "track",
            span(class = paste("rng", cls), style = sprintf("left:%s; width:calc(%s - %s)", X(min(r$p_low, r$p_high)), X(max(r$p_low, r$p_high)), X(min(r$p_low, r$p_high)))),
            span(class = "now", style = sprintf("left:%s", X(r$p_now)))),
        div(class = "vals", pct(r$p_low), " → ", tags$b(class = cls, pct(r$p_high))))
    }))
  })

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
ACC_SEASON_NAME <- c(test = "Held-out test", transfer = "Transfer check")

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
  div(class = "acc-head",
      div(lbl("Model accuracy · final_v1"),
          h2(class = "page", "Tested on races it never saw"),
          p(class = "sec-sub", "Frozen before 2025, then scored once. Saved results only.")),
      seg("acc_outcome", ACC_OUTCOMES, "success_h3")),
  uiOutput("acc_timeline"),
  div(class = "seasons", uiOutput("acc_test"), uiOutput("acc_transfer")),
  div(class = "two",
    div(
      div(style = "display:flex; justify-content:space-between; align-items:flex-start; gap:12px; flex-wrap:wrap",
          div(h3(class = "sec-title", "Predicted vs. happened"),
              p(class = "sec-sub", "Pairs grouped by predicted chance.")),
          seg("acc_season", setNames(names(ACC_SEASONS), ACC_SEASONS), "test")),
      div(style = "margin-top:18px", uiOutput("acc_calibration"))),
    div(uiOutput("acc_compare"))),
  div(class = "disclose",
    details_row("Calibration groups", side = "saved table", tableOutput("acc_bins")),
    details_row("Check on the training seasons", side = "2018-2023", uiOutput("acc_cv_note"), tableOutput("acc_cv")),
    details_row("Limits", tags$ul(
      tags$li("Pairs whose follow-up was interrupted or missing are left out, not counted as failures."),
      tags$li("High-chance groups hold few pairs, and pairs in one race share its conditions."),
      tags$li("Four 2026 Sepang pairs use pit-lane data from the same race."),
      tags$li("Teams chose when to pit: these are associations, not the effect of pitting.")))))

accuracy_server <- function(input, output, session, acc = ACC) {
  oc <- reactive(if (length(input$acc_outcome)) input$acc_outcome else "success_h3")
  season <- reactive(if (length(input$acc_season)) input$acc_season else "test")

  output$acc_timeline <- renderUI({
    pairs_of <- function(n, r) if (length(n) == 1 && !is.na(n)) sprintf("%d pairs · %d races", n, r) else " "
    tr <- acc$training[model_id == "final_v1" & outcome == oc()]
    tu <- if (oc() == "success_h3") acc$tuning[model_id == "baseline_gap_v1"] else data.table()   # every candidate was scored on the same pairs
    sc <- function(s) acc$scores[model_id == "final_v1" & outcome == oc() & split == s]
    step <- function(cls, years, what, sub) div(class = paste("step", cls), div(class = "y", years), div(class = "w", what), div(class = "n", sub))
    div(class = "timeline",
      step("", "2018-2023", "Train", pairs_of(tr$pairs, tr$races)),
      step("", "2024", "Tune and choose", pairs_of(tu$scored_pairs, tu$scored_races)),
      div(class = "freeze", "Frozen"),
      step("eval", "2025", "Held-out test", pairs_of(sc("test")$scored_pairs, sc("test")$scored_races)),
      step("eval", "2026", "Transfer check", pairs_of(sc("transfer")$scored_pairs, sc("transfer")$scored_races)))
  })

  season_tile <- function(sp) renderUI({
    x <- acc$scores[model_id == "final_v1" & outcome == oc() & split == sp]
    if (nrow(x) != 1) return(div(class = "season", p("Saved results unavailable.")))
    bias <- x$calibration_bias
    div(class = "season",
      lbl(sprintf("%s · %s", ACC_SEASONS[[sp]], ACC_SEASON_NAME[[sp]])),
      div(class = "pair",
        div(big_number(x$mean_prediction, "mid pred", 1), div(class = "k", "Predicted on average")),
        div(big_number(x$observed_rate, "mid", 1), div(class = "k", "Happened"))),
      div(class = paste("delta", if (abs(bias) < 0.005) "flat" else if (bias > 0) "down" else "up"),
          span(sprintf("%s %.1f pts", if (bias > 0) "▼" else "▲", abs(100 * bias))),
          span(class = "ctx", if (bias > 0) "happened less often than predicted" else "happened more often than predicted")),
      div(class = "meta", sprintf("%d pairs · %d races · %d without a result", x$scored_pairs, x$scored_races, x$missing_outcome)))
  })
  output$acc_test <- season_tile("test")
  output$acc_transfer <- season_tile("transfer")

  bins <- reactive(acc$calibration[model_id == "final_v1" & outcome == oc() & split == season() & n > 0])
  output$acc_calibration <- renderUI({
    x <- bins()
    validate(need(nrow(x) > 0, "Saved calibration results unavailable."))
    top <- max(c(x$mean_prediction, x$observed_rate))
    fchart("bars", list(
      groups = unname(lapply(seq_len(nrow(x)), function(i) list(label = sprintf("%d–%d%%", 20 * (x$bin[i] - 1), 20 * x$bin[i]),
                                                               pred = x$mean_prediction[i], obs = x$observed_rate[i], n = x$n[i]))),
      ymax = max(0.75, ceiling(top * 4) / 4)), 330)
  })
  outputOptions(output, "acc_calibration", suspendWhenHidden = FALSE)

  output$acc_compare <- renderUI({
    s <- season()
    cmp <- accuracy_compare(acc, oc(), s)
    if (is.null(cmp)) return(p("A same-pairs comparison is unavailable for this selection."))
    f <- cmp$final; b <- cmp$base
    within <- is.finite(cmp$ll_lo) && cmp$ll_lo <= 0 && cmp$ll_hi >= 0
    verdict <- if (!is.finite(cmp$ll_lo)) div(class = "verdict", "No interval saved.")
      else if (within) div(class = "verdict", title = "The 95% paired race-bootstrap interval for the log-loss difference includes zero.", "Difference within noise.")
      else if (cmp$ll_hi < 0) div(class = "verdict up", "Final model better.") else div(class = "verdict down", "Gap-only better.")
    change <- function(d, txt = sprintf("%+.3f", d)) {
      cls <- if (abs(d) < 5e-4) "" else if (d < 0) "up" else "down"   # lower is better
      tags$td(class = cls, txt)
    }
    row <- function(m, tip, fv, bv, ch) tags$tr(tags$td(span(class = "tip", title = tip, m)), tags$td(class = "fin", fv), tags$td(class = "base", bv), ch)
    tagList(
      h3(class = "sec-title", "Against a gap-only model"),
      p(class = "sec-sub", sprintf("%s, same %d pairs. Lower is better.", ACC_SEASONS[[s]], f$scored_pairs)),
      tags$table(class = "ft",
        tags$thead(tags$tr(tags$th(""), tags$th("Final"), tags$th("Gap only"), tags$th("Change"))),
        tags$tbody(
          row("Log loss", "Penalises confident misses most.", sprintf("%.3f", f$log_loss), sprintf("%.3f", b$log_loss), change(f$log_loss - b$log_loss)),
          row("Brier score", "Mean squared error of the chance.", sprintf("%.3f", f$brier), sprintf("%.3f", b$brier), change(f$brier - b$brier)),
          row("Off by", "Average predicted minus happened.", pts(f$calibration_bias), pts(b$calibration_bias),
              { d <- abs(f$calibration_bias) - abs(b$calibration_bias); change(d, sprintf("%+.1f pts", 100 * d)) }))),
      verdict,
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
    p(class = "sec-sub", style = "margin-bottom:10px", sprintf(paste("Each season left out of the fit in turn (%d pairs, %d races). Final minus gap-only log loss",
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
  for (id in c("acc_bins", "acc_cv_note", "acc_cv")) outputOptions(output, id, suspendWhenHidden = FALSE)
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
  title = span("Undercut", span(class = "tag", "F1 STRATEGY")), id = "tab", theme = THEME, window_title = "Undercut", fillable = FALSE,
  header = tags$head(tags$style(HTML(STYLE)), tags$script(HTML(SCRIPT)), tags$script(src = "charts.js")),
  pitwall_ui, whatif_ui, accuracy_ui,
  nav_spacer(),
  nav_item(span(class = "fit", title = paste(
    "final_v1 was chosen on 2024 and frozen before any 2025 race was scored (refitted on 2018 to 2024).",
    "What-if refits the same model on 2018 to 2023, the report's window."), tags$i(), "final_v1 · frozen before 2025")))

server <- function(input, output, session) {
  wi <- whatif_server(input, output, session)
  accuracy_server(input, output, session)
}

shinyApp(ui, server)
