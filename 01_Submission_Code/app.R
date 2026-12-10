# Standalone submission: Run App in RStudio or use the Windows launcher.
version <- paste(R.version$major, strsplit(R.version$minor, ".", fixed=TRUE)[[1]][1], sep=".")
.libPaths(c(file.path(Sys.getenv("LOCALAPPDATA"), "R/win-library", version), .libPaths()))
suppressPackageStartupMessages({
  library(shiny)
  library(ggplot2)
})
source("model.R", local=TRUE)
source("validation.R", local = TRUE)
VALIDATION <- validation_load()

EX <- build_explorer()
DEFAULT_OUTCOME <- "success_common_h3"
RANGES <- EX[[DEFAULT_OUTCOME]]$ranges
# The report's bootstrap ranges for the plain pair (R/05_bootstrap.R), shown when the
# inputs match one of its grid points. Training races only.
BOOT_FILE <- file.path("data", "window_grid.csv")
info <- jsonlite::fromJSON(file.path("data", "run.json"))
stopifnot(identical(info$split, "train"),
          identical(unname(tools::md5sum(BOOT_FILE)), info$window_grid_md5))
BOOT <- fread(BOOT_FILE)
RESPONSES <- setNames(names(DELAY_LABELS), DELAY_LABELS)
GROUP_LABEL <- setNames(paste("Rival pits", DELAY_LABELS), names(DELAY_LABELS))
GROUP_COLOUR <- c(d1 = "#2563eb", d23 = "#ea580c")

pct <- function(p, digits = 0) ifelse(is.na(p), "n/a", paste0(formatC(100 * p, format = "f", digits = digits), "%"))
sec <- function(x) ifelse(is.na(x), "not reached", paste0(formatC(x, format = "f", digits = 2), " s"))

#' Where a feature's slider starts: the plain-pair value on the slider's step.
slider_plain <- function(col, outcome = DEFAULT_OUTCOME) {
  step <- FEATURES[column == col, step]
  round(EX[[outcome]]$ranges[column == col]$plain / step) * step
}

# How each slider's value is written next to its name, and the words at its two ends.
SLIDER_STYLE <- data.table(
  column = c("gap", FEATURES$column),
  unit = c(" s", " laps", " s/lap", "", "", "", " s", "", " \u00b0C"),
  digits = c(2, 0, 2, 0, 0, 0, 1, 3, 0),
  sign = c(FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
  left = c("Right behind", "Yours newer", "You faster", "None", "Near the front", "Clear air", "Short lane", "Hard to pass", "Cool"),
  right = c("Far back", "Yours older", "You slower", "More", "Farther back", "Traffic", "Long lane", "Easy to pass", "Hot"))

#' A value written the way the app's JavaScript writes it (keep the two in step).
format_value <- function(col, v) {
  st <- SLIDER_STYLE[column == col]
  txt <- formatC(v, format = "f", digits = st$digits)
  if (st$sign && v > 0) txt <- paste0("+", txt)
  paste0(txt, st$unit)
}

#' A slider with its name and value on one row, a hint, and words at its two ends.
slider_marker <- function(id, min, max, value) {
  fraction <- if (max > min) (value - min) / (max - min) else 0.5
  # The handle center travels over the track width minus its 20px diameter.
  list(id = id, left = sprintf("calc(%.8f%% + %.8fpx)", 100 * fraction, 10 * (1 - 2 * fraction)),
       description = paste("Reset value", format_value(id, value)))
}

nice_slider <- function(id, label, min, max, value, step, help = NULL, mark_default = FALSE) {
  st <- SLIDER_STYLE[column == id]
  mark <- if (mark_default) slider_marker(id, min, max, value)
  div(class = "ctl", id = paste0("ctl-", id),
      div(class = "ctl-head", tags$span(class = "ctl-name", id = paste0("label-", id), label),
          tags$span(class = "ctl-val", id = paste0("val-", id), `data-unit` = st$unit,
                    `data-digits` = st$digits, `data-sign` = as.integer(st$sign), format_value(id, value))),
      div(class = if (mark_default) "marked-track",
        sliderInput(id, NULL, min = min, max = max, value = value, step = step, ticks = FALSE, width = "100%"),
        if (mark_default) span(class = "default-marker", id = paste0("marker-", id),
                               style = paste0("left:", mark$left), title = mark$description, `aria-hidden` = "true"),
        if (mark_default) span(class = "sr-only", id = paste0("default-", id), mark$description)),
      div(class = "ctl-ends", tags$span(st$left), tags$span(st$right)),
      if (!is.null(help)) div(class = "ctl-help", help))
}

feature_slider <- function(col) {
  f <- FEATURES[column == col]; r <- RANGES[column == col]
  nice_slider(col, f$label, r$min, r$max, slider_plain(col), f$step, f$help, mark_default = TRUE)
}

segment_control <- function(id, label, choices, selected = unname(choices[1])) {
  label_id <- paste0("label-", id)
  div(class = "ctl seg",
    div(class = "ctl-head", span(class = "ctl-name", id = label_id, label)),
    tagAppendAttributes(radioButtons(id, NULL, choices = choices, selected = selected, inline = TRUE, width = "100%"),
                        role = "radiogroup", `aria-labelledby` = label_id))
}

STYLE <- "
:root { --ink:#0f172a; --muted:#64748b; --line:#e2e8f0; --bg:#f4f5f7; --card:#ffffff;
        --d1:#2563eb; --d23:#ea580c; --accent:#e11d2e; }
body { background:var(--bg); color:var(--ink); font-family:Inter, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif; }
.topbar { background:#0b0f19; color:#fff; padding:18px 28px 16px; border-bottom:3px solid var(--accent); margin:0 -15px 22px; }
.topbar h1 { font-size:22px; font-weight:700; margin:0; letter-spacing:-0.01em; }
.topbar p { margin:4px 0 0; color:#a3adbd; font-size:13.5px; }
.topbar .pill { float:right; margin-top:4px; font-size:12px; color:#cbd5e1; border:1px solid #334155; border-radius:999px; padding:4px 12px; }
.card { background:var(--card); border:1px solid var(--line); border-radius:14px; padding:18px 20px; margin-bottom:16px;
        box-shadow:0 1px 2px rgba(15,23,42,.04); }
.card h3 { font-size:13px; font-weight:700; text-transform:uppercase; letter-spacing:.06em; color:var(--muted); margin:0 0 14px; }
.card h4 { font-size:12.5px; font-weight:600; color:var(--muted); margin:18px 0 8px; }
.card .shiny-plot-output img { max-width:100%; object-fit:contain; }
.ctl { margin-bottom:14px; }
.ctl-head { display:flex; justify-content:space-between; align-items:baseline; font-size:14px; }
.ctl-name { font-weight:600; }
.ctl-val { font-weight:700; font-variant-numeric:tabular-nums; }
.ctl .form-group { margin:0; }
.ctl-ends { display:flex; justify-content:space-between; font-size:11.5px; color:var(--muted); margin-top:-4px; }
.ctl-help { font-size:12px; color:var(--muted); margin-top:3px; line-height:1.35; }
.irs--shiny { height:30px; }
.irs--shiny .irs-single, .irs--shiny .irs-min, .irs--shiny .irs-max { display:none !important; }
.irs--shiny .irs-line { top:12px; height:6px; background:#e5e7eb; border:none; border-radius:3px; }
.irs--shiny .irs-bar { top:12px; height:6px; background:var(--ink); border:none; border-radius:3px; }
.irs--shiny .irs-handle { top:5px; width:20px; height:20px; border:2px solid #1d4ed8; background:#2563eb; box-shadow:0 1px 3px rgba(0,0,0,.25); }
.irs--shiny .irs-handle:hover, .irs--shiny .irs-handle.state_hover { background:#1d4ed8; }
.marked-track { position:relative; padding-bottom:6px; }
.default-marker, .default-key { background:#b91c1c; border-radius:50%; width:7px; height:7px; }
.default-marker { position:absolute; top:28px; transform:translateX(-50%); z-index:1; }
.default-marker::before { content:''; position:absolute; width:1px; height:5px; background:#b91c1c; bottom:6px; left:3px; }
.default-key { display:inline-block; margin-right:5px; }
.handle-key { display:inline-block; background:#2563eb; border-radius:50%; width:11px; height:11px; margin:0 5px 0 12px; }
.seg .form-group { margin:6px 0 0; }
.seg .shiny-options-group { display:flex; background:#eef0f3; border-radius:10px; padding:3px; }
.seg label.radio-inline { flex:1; margin:0 !important; padding:0 !important; }
.seg input[type=radio] { position:absolute; opacity:0; }
.seg label.radio-inline span { display:block; text-align:center; padding:7px 4px; border-radius:8px; font-size:13.5px; cursor:pointer; color:#334155; }
.seg input:checked + span { background:#fff; color:var(--ink); font-weight:600; box-shadow:0 1px 3px rgba(15,23,42,.15); }
.seg input:focus-visible + span { outline:2px solid #2563eb; }
.pitwall-frame { width:100%; height:clamp(560px, 88vh, 1050px); border:1px solid var(--line); border-radius:12px; background:#0b0f19; }
.btn-reset { width:100%; border-radius:10px; border:1px solid var(--line); background:#fff; font-weight:600; padding:8px; }
.btn-reset:hover { background:#f8fafc; }
details.settings summary { cursor:pointer; font-size:13px; font-weight:700; text-transform:uppercase; letter-spacing:.06em; color:var(--muted); }
details.settings[open] summary { margin-bottom:12px; }
details.settings label { font-size:13px; }
.hero { display:flex; gap:28px; align-items:stretch; flex-wrap:wrap; }
.hero-main { flex:1 1 300px; }
.hero-side { flex:0 1 260px; border-left:1px solid var(--line); padding-left:24px; display:flex; flex-direction:column; gap:12px; justify-content:center; }
.nearby-observed { display:flex; align-items:center; justify-content:space-between; flex-wrap:wrap;
                   gap:12px 24px; border-top:1px solid var(--line); margin-top:16px; padding-top:14px; }
.nearby-observed h3 { margin-bottom:6px; }
.nearby-observed .seg { flex:1 1 180px; max-width:240px; margin:0; }
.eyebrow { font-size:13px; color:var(--muted); font-weight:500; }
.big { font-size:76px; font-weight:800; line-height:1; letter-spacing:-0.03em; margin:6px 0 2px; font-variant-numeric:tabular-nums; }
.big-sub { font-size:15px; color:#334155; }
.gauge { position:relative; height:12px; background:#eef0f3; border-radius:6px; margin:18px 0 6px; }
.gauge .range { position:absolute; top:0; bottom:0; border-radius:6px; opacity:.25; }
.gauge .fill { position:absolute; top:0; bottom:0; left:0; border-radius:6px; }
.gauge .tick { position:absolute; top:-4px; bottom:-4px; width:1px; background:#94a3b8; }
.gauge-scale { position:relative; height:14px; font-size:11px; color:var(--muted); }
.gauge-scale span { position:absolute; transform:translateX(-50%); }
.stat .k { font-size:12px; color:var(--muted); }
.stat .v { font-size:16px; font-weight:700; font-variant-numeric:tabular-nums; }
.chip { display:inline-block; font-size:12.5px; font-weight:700; padding:2px 9px; border-radius:999px; }
.chip.up { background:#dcfce7; color:#166534; } .chip.down { background:#fee2e2; color:#991b1b; } .chip.flat { background:#eef0f3; color:#475569; }
.note { font-size:13px; color:#713f12; background:#fef9c3; border:1px solid #fde68a; padding:8px 12px; border-radius:10px; margin-top:10px; }
.tiles { display:flex; gap:16px; flex-wrap:wrap; }
.tile { flex:1 1 200px; background:var(--card); border:1px solid var(--line); border-radius:14px; padding:16px 18px; }
.tile .k { font-size:12.5px; color:var(--muted); font-weight:600; }
.tile .row2 { display:flex; justify-content:space-between; align-items:baseline; margin-top:8px; font-size:14px; }
.tile .row2 b { font-size:20px; font-variant-numeric:tabular-nums; }
.dot { display:inline-block; width:9px; height:9px; border-radius:50%; margin-right:7px; }
.sub { font-size:12.5px; color:var(--muted); margin:-6px 0 8px; }
details.about summary { cursor:pointer; font-weight:600; font-size:13.5px; }
details.about p { font-size:13px; color:#475569; margin-top:10px; }
"

# Writes each slider's value next to its name as it moves (same format as format_value()).
SCRIPT <- "
$(document).on('shiny:inputchanged', function(e) {
  var el = document.getElementById('val-' + e.name);
  if (!el || e.value === null) return;
  var v = +e.value, t = v.toFixed(+el.dataset.digits);
  if (el.dataset.sign === '1' && v > 0) t = '+' + t;
  el.textContent = t + el.dataset.unit;
});
$(function() {
  function labelSlider(control) {
    var input = control.querySelector('input.js-range-slider');
    if (!input) return;
    var target = control.querySelector('.irs-line');
    [input, target].filter(Boolean).forEach(function(el) {
      el.setAttribute('aria-labelledby', 'label-' + input.id);
      if (document.getElementById('default-' + input.id)) {
        el.setAttribute('aria-describedby', 'default-' + input.id);
      }
    });
  }
  $(document).on('shiny:bound', function(event) {
    var control = event.target.closest('.ctl');
    if (control) labelSlider(control);
  });
  document.querySelectorAll('.ctl').forEach(labelSlider);
  Shiny.addCustomMessageHandler('race-slider-defaults', function(markers) {
    markers.forEach(function(mark) {
      var dot = document.getElementById('marker-' + mark.id);
      dot.style.left = mark.left;
      dot.title = mark.description;
      document.getElementById('default-' + mark.id).textContent = mark.description;
    });
  });
});
"

ui <- fluidPage(
  title = "Undercut explorer",
  tags$head(
    tags$style(HTML(STYLE)), tags$script(HTML(SCRIPT))),
  div(class = "topbar",
      span(class = "pill", "Fitted on the 2018 to 2023 races"),
      h1("Undercut explorer"),
      p("Historical undercuts in dry, fully green cycles, conditional on the rival stopping 1 to 3 laps later."),
      p("For education and retrospective analysis. These scenarios do not establish whether pitting is better than staying out.")),
  div(class = "explorer-tabs", tabsetPanel(id = "explorer_tab",
    tabPanel("Predictions", value = "predictions", fluidRow(
    column(4,
      div(class = "card",
        h3("The pit cycle"),
        nice_slider("gap", "Gap to the rival when you pit", 0.1, 6, 1, 0.05),
        segment_control("response", "The rival pits", RESPONSES)),
      conditionalPanel("input.model !== 'baseline_gap_v1'",
        div(class = "card", h3("The race situation"),
          p(class = "ctl-help", span(class = "default-key", `aria-hidden` = "true"), "Reset value",
            span(class = "handle-key", `aria-hidden` = "true"), "Current selection"),
          h4("Cars and tyres"),
          conditionalPanel("input.model === 'final_position_v2'", feature_slider("chaser_position_at_ref")),
          conditionalPanel("input.model === 'primary_v1'", feature_slider("cars_between_at_ref")),
          feature_slider("tyre_age_diff"),
          conditionalPanel("input.model === 'final_position_v2'", feature_slider("recent_pace_diff_sec")),
          feature_slider("rejoin_traffic_cars"),
          h4("Circuit and weather"),
          lapply(c("circuit_pitlane_median_sec", "overtaking_difficulty"), feature_slider),
          conditionalPanel("input.model === 'final_position_v2'", feature_slider("track_temp_c")),
          actionButton("reset", "Reset to training defaults", class = "btn-reset"))),
      div(class = "card",
        tags$details(class = "settings",
          tags$summary("Model settings"),
          selectInput("model", "Model", choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS), width = "100%"),
          selectInput("outcome", "What counts as sticking",
                      choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES), width = "100%")))
    ),
    column(8,
      div(class = "card", uiOutput("headline"),
          tags$section(class = "nearby-observed", `aria-labelledby` = "nearby-observed-title",
            div(h3("Nearby observed", id = "nearby-observed-title"),
                uiOutput("nearby_observed", `aria-live` = "polite")),
            segment_control("history_cars", "Cars between drivers", CAR_GROUPS))),
      uiOutput("crossings"),
      div(class = "card", style = "margin-top:16px",
          h3("Chance by starting gap"),
          plotOutput("curve", height = "360px")),
      div(class = "card",
          h3("What moves it most, from here"),
          p(class = "sub", "Each input from its 10th to its 90th percentile in training, everything else as set."),
          plotOutput("swings", height = "330px")),
      div(class = "card", uiOutput("about"))
    )
    )),
    tabPanel("Pit Wall Assistant", value = "pit_wall",
      tags$p("Original-model replay using frozen primary-outcome predictions (final_v1)."),
      tags$iframe(class = "pitwall-frame", src = "Pit_Wall_Assistant.html",
                  title = "Pit Wall Assistant race replay")),
    validation_ui("model_validation")
  ))
)

server <- function(input, output, session) {
  group <- reactive(req(input$response) |> match.arg(names(DELAY_LABELS)))
  validation_server("model_validation", VALIDATION, EX, group)
  # A slider sits on its step, so its starting position is the plain-pair value rounded
  # (23.2 s for 23.192 s, say). At that position the exact plain-pair value is used, so
  # the scenario uses the fitted model's reference profile at the reset setting.
  used <- reactive(SPECS[[req(input$model)]]$numeric)
  at_default <- function(col) isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9)
  values <- reactive(setNames(lapply(used(), function(col) {
    if (is.null(input[[col]]) || at_default(col)) EX[[input$outcome]]$ranges[column == col]$plain else input[[col]]
  }), used()))

  observeEvent(input$reset, {
    for (col in used()) updateSliderInput(session, col, value = slider_plain(col, input$outcome))
  })

  observeEvent(input$outcome, {
    r <- EX[[input$outcome]]$ranges
    markers <- lapply(FEATURES$column, function(col) {
      range <- r[column == col]
      value <- slider_plain(col, input$outcome)
      updateSliderInput(session, col, min = range$min, max = range$max, value = value)
      slider_marker(col, range$min, range$max, value)
    })
    session$sendCustomMessage("race-slider-defaults", markers)
  }, ignoreInit = TRUE)

  point <- reactive(scenario_point(EX, input$outcome, input$model, input$gap, group(), values()))
  curves <- reactive({
    gs <- comparison_groups(input$outcome, group())
    lapply(setNames(gs, gs), function(g) scenario_curve(EX, input$outcome, input$model, g, values()))
  })
  plain_curve <- reactive(scenario_curve(EX, input$outcome, input$model, group()))
  is_plain <- reactive(all(vapply(used(), at_default, logical(1))))

  output$nearby_observed <- renderUI({
    cars <- req(input$history_cars)
    obs <- observed_near(EX, req(input$outcome), req(input$gap), group(), cars)
    div(class = "stat",
      div(class = "k", sprintf("Starting gap %.2f\u2013%.2f s", max(obs$lo, 0), obs$hi)),
      div(class = "v",
        if (obs$n) sprintf("%d successes in %d matchups with a known outcome (%s)",
                          obs$kept, obs$n, pct(obs$kept / obs$n))
        else "No comparable training matchups with a known outcome."))
  })

  output$headline <- renderUI({
    pt <- point(); g <- group(); col <- GROUP_COLOUR[[g]]
    s <- EX[[input$outcome]]$support[delay_group == g]
    notes <- list()
    if (input$outcome == "success_h3")
      notes <- c(notes, list(div(class = "note", "Primary outcome: measured from the later out-lap. Only the selected response is shown; use common lap to compare responses.")))
    if (g == "d23" && input$model != "baseline_gap_v1")
      notes <- c(notes, list(div(class = "note",
        "2 or 3 laps later uses one pooled estimate.")))
    if (input$gap < s$lo || input$gap > s$hi)
      notes <- c(notes, list(div(class = "note", sprintf(
        "Known training outcomes span gaps from %.2f to %.2f s for this response. The selected gap requires extrapolation.", s$lo, s$hi))))
    outside <- used()[vapply(used(), function(col) {
      r <- EX[[input$outcome]]$ranges[column == col]; v <- values()[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1))]
    if (length(outside))
      notes <- c(notes, list(div(class = "note", paste0("Outside the middle 90% of training matchups: ",
                                                         paste(FEATURES[column %in% outside, label], collapse = ", "), "."))))
    boot <- if (nrow(BOOT) && is_plain() && abs(input$gap * 10 - round(input$gap * 10)) < 1e-9)
      BOOT[model_id == input$model & outcome == input$outcome & delay_group == g & abs(gap_sec - input$gap) < 1e-9]
    stat <- function(k, v) div(class = "stat", div(class = "k", k), div(class = "v", v))
    interval_label <- if (SPECS[[input$model]]$random_intercept) "Approx. 95% fit interval (race SD fixed)" else "Approx. 95% fit interval"
    side <- list(stat(interval_label, paste(pct(pt$lo), "to", pct(pt$hi))))
    if (length(boot) && nrow(boot) == 1)
      side <- c(side, list(stat("Report's range (1,000 resampled sets of races)", paste(pct(boot$p_lo), "to", pct(boot$p_hi)))))
    if (!is_plain() && input$model != "baseline_gap_v1") {
      base <- scenario_point(EX, input$outcome, input$model, input$gap, g)$p
      d <- round(100 * (pt$p - base))
      cls <- if (d > 0) "up" else if (d < 0) "down" else "flat"
      side <- c(side, list(div(class = "stat", div(class = "k", "Against training defaults"),
        span(class = paste("chip", cls), sprintf("%s%d pts", if (d > 0) "+" else "", d)))))
    }
    w <- function(x) sprintf("%.1f%%", 100 * min(max(x, 0), 1))
    tagList(
      div(class = "hero",
        div(class = "hero-main",
          div(class = "eyebrow", sprintf("From %.2f s behind \u00b7 %s", input$gap, GROUP_LABEL[[g]])),
          div(class = "big", style = paste0("color:", col), pct(pt$p)),
          div(class = "big-sub", if (input$outcome == "success_common_h3")
            "chance of being ahead at your stop lap + 4 and every boundary through lap + 7"
            else "chance of being ahead at the later out-lap and every boundary through 3 more laps"),
          div(class = "gauge",
              if (is.finite(pt$lo) && is.finite(pt$hi))
                div(class = "range", style = sprintf("left:%s; width:%s; background:%s", w(pt$lo), w(pt$hi - pt$lo), col)),
              div(class = "fill", style = sprintf("width:%s; background:%s", w(pt$p), col)),
              div(class = "tick", style = "left:25%"), div(class = "tick", style = "left:50%"), div(class = "tick", style = "left:75%")),
          div(class = "gauge-scale", span(style = "left:0%; transform:none", "0%"), span(style = "left:25%", "25%"),
              span(style = "left:50%", "50%"), span(style = "left:75%", "75%"), span(style = "left:100%; transform:translateX(-100%)", "100%"))),
        div(class = "hero-side", div(class = "eyebrow", EXPLORER_MODELS[[input$model]]), side)),
      notes)
  })

  plot_theme <- function(size) theme_minimal(base_size = size) +
    theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = "#eef0f3"), axis.title = element_text(colour = "#64748b"),
          axis.text = element_text(colour = "#475569"), legend.position = "top", legend.justification = "left",
          legend.text = element_text(colour = "#334155", size = size * 0.9),
          axis.text.y = element_text(colour = "#334155", size = size * 0.85), plot.margin = margin(4, 8, 4, 4))

  output$curve <- renderPlot({
    cs <- rbindlist(curves()); g <- group(); col <- GROUP_COLOUR[[g]]
    sel <- cs[delay_group == g]
    pc <- plain_curve()
    pt <- point()
    p <- ggplot() +
      annotate("text", x = 6, y = c(0.5, 0.25), label = c("50%", "25%"), hjust = 1, vjust = -0.5, size = 3.4, colour = "#94a3b8") +
      geom_hline(yintercept = c(0.25, 0.5), linetype = "dashed", colour = "#cbd5e1") +
      geom_ribbon(data = sel, aes(gap_sec, ymin = lo, ymax = hi), fill = col, alpha = 0.12) +
      geom_line(data = cs, aes(gap_sec, p, colour = delay_group, linewidth = delay_group == g), lineend = "round") +
      scale_linewidth_manual(values = c(`TRUE` = 1.8, `FALSE` = 0.8), guide = "none") +
      scale_colour_manual(values = GROUP_COLOUR, labels = GROUP_LABEL, name = NULL)
    if (!is_plain() && input$model != "baseline_gap_v1")
      p <- p + geom_line(data = pc, aes(gap_sec, p, linetype = "Training defaults, same response"), colour = col) +
        scale_linetype_manual(values = c("Training defaults, same response" = "22"), name = NULL)
    p + geom_segment(aes(x = input$gap, xend = input$gap, y = 0, yend = pt$p), colour = "#94a3b8", linetype = "dotted") +
      geom_point(aes(x = input$gap, y = pt$p), size = 5, colour = "white") +
      geom_point(aes(x = input$gap, y = pt$p), size = 3.4, colour = col) +
      annotate("label", x = input$gap, y = pt$p, label = pct(pt$p), vjust = -0.7, hjust = if (input$gap > 5) 1 else 0.2,
               fontface = "bold", colour = col, fill = "white", linewidth = 0, size = 4.6) +
      scale_x_continuous("Gap to the rival when you pit (s)", limits = c(0, 6), breaks = 0:6, expand = expansion(add = 0.05)) +
      scale_y_continuous(NULL, limits = c(0, 1.05), breaks = seq(0, 1, 0.25), labels = function(x) pct(x)) +
      guides(colour = guide_legend(order = 1, override.aes = list(colour = unname(GROUP_COLOUR[unique(cs$delay_group)]), linewidth = 1.4)),
             linetype = guide_legend(order = 2, override.aes = list(colour = "#475569"))) +
      plot_theme(14)
  })

  output$crossings <- renderUI({
    cs <- curves()
    line <- function(g, k) div(class = "row2",
      span(span(class = "dot", style = paste0("background:", GROUP_COLOUR[[g]])), GROUP_LABEL[[g]]),
      tags$b(crossing_description(cs[[g]], k)))
    tile <- function(title, k) div(class = "tile", div(class = "k", title), lapply(names(cs), line, k = k))
    div(class = "tiles", tile("Chance falls below 50% at a gap of", "p50"), tile("Chance falls below 25% at a gap of", "p25"))
  })

  output$swings <- renderPlot({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (!nrow(sw)) return(ggplot() + annotate("text", 0, 0, label = "The gap-only model uses no other input.") + theme_void())
    fmt <- function(col, v) if (FEATURES[column == col, integer]) format(round(v)) else format(signif(v, 3))
    sw[, label := sprintf("%s\n%s to %s", label, mapply(fmt, column, low_value), mapply(fmt, column, high_value))]
    sw <- sw[order(abs(p_high - p_low))]
    sw[, label := factor(label, levels = label)]
    up <- sw$p_high >= sw$p_low
    ggplot(sw, aes(y = label)) +
      geom_segment(aes(x = p_low, xend = p_high, yend = label), colour = ifelse(up, "#bbf7d0", "#fecaca"),
                   linewidth = 5, lineend = "round") +
      geom_vline(xintercept = sw$p_now[1], colour = GROUP_COLOUR[[group()]], linewidth = 0.8) +
      geom_point(aes(x = p_low), colour = "#475569", size = 3) +
      geom_point(aes(x = p_high), colour = ifelse(up, "#15803d", "#b91c1c"), size = 3.4, shape = 17) +
      scale_x_continuous("Chance if only this input moves (circle: first value, triangle: second)",
                         labels = function(x) pct(x)) +
      labs(y = NULL) + plot_theme(14) + theme(panel.grid.major.x = element_line(colour = "#eef0f3"),
                                              panel.grid.major.y = element_blank())
  })

  output$about <- renderUI({
    m <- EX[[input$outcome]]$models[[input$model]]
    tags$details(class = "about", tags$summary("About this model"),
      p(sprintf("%s (%s) was fitted on %d matchups from %d races in 2018\u20132023.",
                EXPLORER_MODELS[[input$model]], m$spec$model_id, m$n, m$races)),
      if (m$spec$random_intercept) p("The estimate averages over race effects. The pointwise 95% fit interval holds the estimated race-to-race standard deviation fixed."),
      if (input$model == DEFAULT_MODEL) p("The revised model uses the chaser's race position at the starting-gap reference lap. Model Validation shows its training-season checks."))
  })
}

shinyApp(ui, server)
