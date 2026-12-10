# app.R: the undercut explorer. Move the gap, the rival's response and the race
# situation, and see the model's chance that the undercut sticks.
#
# Run from the repository root:
#   Rscript -e "shiny::runApp('R/explorer', launch.browser = TRUE)"
#
# At start-up the app refits the models on the 2018-2023 training races with the code
# in R/03_model.R (about two seconds) and then only predicts. See R/explorer/README.md.

suppressPackageStartupMessages({
  library(shiny)
  library(ggplot2)
})
source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "explorer", "model.R")))

EX <- build_explorer()
DEFAULT_OUTCOME <- "success_common_h3"
RANGES <- EX[[DEFAULT_OUTCOME]]$ranges
# The report's bootstrap ranges for the plain pair (R/05_bootstrap.R), shown when the
# inputs match one of its grid points. Training races only.
BOOT_FILE <- file.path(ROOT, "R", "output", "app", "window_grid.csv")
BOOT <- if (file.exists(BOOT_FILE)) fread(BOOT_FILE) else data.table()
RESPONSES <- c("1 lap later" = 1, "2 laps later" = 2, "3 laps later" = 3)
GROUP_LABEL <- c(d1 = "Rival stops 1 lap later", d23 = "Rival stops 2 or 3 laps later")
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
  unit = c(" s", " laps", " s/lap", "", "", " s", "", " &deg;C"),
  digits = c(2, 0, 2, 0, 0, 1, 3, 0),
  sign = c(FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE),
  left = c("Right behind", "Yours newer", "You faster", "None", "Clear air", "Short lane", "Hard to pass", "Cool"),
  right = c("Far back", "Yours older", "You slower", "More", "Traffic", "Long lane", "Easy to pass", "Hot"))

#' A value written the way the app's JavaScript writes it (keep the two in step).
format_value <- function(col, v) {
  st <- SLIDER_STYLE[column == col]
  txt <- formatC(v, format = "f", digits = st$digits)
  if (st$sign && v > 0) txt <- paste0("+", txt)
  paste0(txt, st$unit)
}

#' A slider with its name and value on one row, a hint, and words at its two ends.
nice_slider <- function(id, label, min, max, value, step, help = NULL) {
  st <- SLIDER_STYLE[column == id]
  div(class = "ctl",
      div(class = "ctl-head", tags$span(class = "ctl-name", label),
          tags$span(class = "ctl-val", id = paste0("val-", id), `data-unit` = st$unit,
                    `data-digits` = st$digits, `data-sign` = as.integer(st$sign), HTML(format_value(id, value)))),
      sliderInput(id, NULL, min = min, max = max, value = value, step = step, ticks = FALSE, width = "100%"),
      div(class = "ctl-ends", tags$span(st$left), tags$span(st$right)),
      if (!is.null(help)) div(class = "ctl-help", help))
}

feature_slider <- function(col) {
  f <- FEATURES[column == col]; r <- RANGES[column == col]
  label <- if (f$evidence == "weak") tagList(f$label, span(class = "weak", WEAK_TAG)) else f$label
  nice_slider(col, label, r$min, r$max, slider_plain(col), f$step, f$help)
}

#' The swing chart's label for an input, marked when its effect is not confirmed.
swing_label <- function(col, label) ifelse(FEATURES[match(col, column), evidence] == "weak",
                                           paste0(label, " (", WEAK_TAG, ")"), label)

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
.irs--shiny .irs-handle { top:5px; width:20px; height:20px; border:2px solid var(--ink); background:#fff; box-shadow:0 1px 3px rgba(0,0,0,.25); }
.irs--shiny .irs-handle:hover, .irs--shiny .irs-handle.state_hover { background:#f1f5f9; }
.seg .form-group { margin:6px 0 0; }
.seg .shiny-options-group { display:flex; background:#eef0f3; border-radius:10px; padding:3px; }
.seg label.radio-inline { flex:1; margin:0 !important; padding:0 !important; }
.seg input[type=radio] { position:absolute; opacity:0; }
.seg label.radio-inline span { display:block; text-align:center; padding:7px 4px; border-radius:8px; font-size:13.5px; cursor:pointer; color:#334155; }
.seg input:checked + span { background:#fff; color:var(--ink); font-weight:600; box-shadow:0 1px 3px rgba(15,23,42,.15); }
.btn-reset { width:100%; border-radius:10px; border:1px solid var(--line); background:#fff; font-weight:600; padding:8px; }
.btn-reset:hover { background:#f8fafc; }
details.settings summary { cursor:pointer; font-size:13px; font-weight:700; text-transform:uppercase; letter-spacing:.06em; color:var(--muted); }
details.settings[open] summary { margin-bottom:12px; }
details.settings label { font-size:13px; }
.hero { display:flex; gap:28px; align-items:stretch; flex-wrap:wrap; }
.hero-main { flex:1 1 300px; }
.hero-side { flex:0 1 260px; border-left:1px solid var(--line); padding-left:24px; display:flex; flex-direction:column; gap:12px; justify-content:center; }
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
.weak { display:inline-block; margin-left:7px; font-size:10.5px; font-weight:600; text-transform:uppercase; letter-spacing:.04em;
        color:#64748b; background:#eef0f3; border-radius:999px; padding:1px 7px; vertical-align:1px; }
.big.unsupported { opacity:.4; }
.note.strong { background:#fee2e2; border-color:#fecaca; color:#7f1d1d; }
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
  el.innerHTML = t + el.dataset.unit;
});
"

ui <- fluidPage(
  title = "Undercut explorer",
  tags$head(
    tags$link(rel = "stylesheet", href = "https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap"),
    tags$style(HTML(STYLE)), tags$script(HTML(SCRIPT))),
  div(class = "topbar",
      span(class = "pill", "Fitted on the 2018 to 2023 races"),
      h1("Undercut explorer"),
      p("Historical undercuts in dry, fully green cycles, conditional on the rival stopping 1 to 3 laps later."),
      p("For education and retrospective analysis. These scenarios do not establish whether pitting is better than staying out.")),
  fluidRow(
    column(4,
      div(class = "card",
        h3("The pit cycle"),
        nice_slider("gap", "Gap to the rival when you pit", 0.1, 6, 1, 0.05),
        div(class = "ctl seg", div(class = "ctl-head", span(class = "ctl-name", "The rival pits")),
            radioButtons("response", NULL, choices = RESPONSES, selected = 1, inline = TRUE, width = "100%"))),
      div(class = "card",
        h3("The race situation"),
        p(class = "sub", "Starts at the plain pair: no car between, average pace, tyres, circuit and weather."),
        h4("Backed by past races"),
        lapply(c("recent_pace_diff_sec", "cars_between_at_ref"), feature_slider),
        h4("Weak evidence: effect not confirmed in past races"),
        p(class = "sub", "The model uses these, but their effects are small next to their uncertainty. Read any change they make as a guess."),
        lapply(c("tyre_age_diff", "rejoin_traffic_cars", "circuit_pitlane_median_sec", "overtaking_difficulty", "track_temp_c"),
               feature_slider),
        actionButton("reset", "Reset to the plain pair", class = "btn-reset")),
      div(class = "card",
        tags$details(class = "settings",
          tags$summary("Model settings"),
          selectInput("model", "Model", choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS), width = "100%"),
          selectInput("outcome", "What counts as sticking",
                      choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES), width = "100%")))
    ),
    column(8,
      div(class = "card", uiOutput("headline")),
      uiOutput("crossings"),
      div(class = "card", style = "margin-top:16px",
          h3("Chance across every gap"),
          plotOutput("curve", height = "360px")),
      div(class = "card",
          h3("What moves it most, from here"),
          p(class = "sub", "Each input from its 10th to its 90th percentile in training, everything else as set."),
          plotOutput("swings", height = "330px")),
      div(class = "card", uiOutput("about"))
    )
  )
)

server <- function(input, output, session) {
  # A slider sits on its step, so its starting position is the plain-pair value rounded
  # (23.2 s for 23.192 s, say). At that position the exact plain-pair value is used, so
  # the starting screen gives the report's numbers.
  values <- reactive(setNames(lapply(FEATURES$column, function(col) {
    if (isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9))
      EX[[input$outcome]]$ranges[column == col]$plain else input[[col]]
  }), FEATURES$column))
  group <- reactive(delay_group_of(input$response))

  observeEvent(input$reset, {
    for (i in seq_len(nrow(FEATURES))) {
      f <- FEATURES[i]
      updateSliderInput(session, f$column, value = slider_plain(f$column, input$outcome))
    }
  })

  observeEvent(input$outcome, {
    r <- EX[[input$outcome]]$ranges
    for (col in FEATURES$column)
      updateSliderInput(session, col, min = r[column == col]$min,
                        max = r[column == col]$max, value = slider_plain(col, input$outcome))
  }, ignoreInit = TRUE)

  point <- reactive(scenario_point(EX, input$outcome, input$model, input$gap, group(), values()))
  curves <- reactive({
    gs <- comparison_groups(input$outcome, group())
    lapply(setNames(gs, gs), function(g) scenario_curve(EX, input$outcome, input$model, g, values()))
  })
  plain_curve <- reactive(scenario_curve(EX, input$outcome, input$model, group()))
  is_plain <- reactive(all(vapply(FEATURES$column, function(col)
    isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9), logical(1))))

  output$headline <- renderUI({
    pt <- point(); g <- group(); col <- GROUP_COLOUR[[g]]
    s <- EX[[input$outcome]]$support[delay_group == g]
    obs <- observed_near(EX, input$outcome, input$gap, g)
    notes <- list()
    if (input$outcome == "success_h3")
      notes <- c(notes, list(div(class = "note", "Primary outcome: measured from the later out-lap. Only the selected response is shown; use common lap to compare responses.")))
    if (as.integer(input$response) > 1)
      notes <- c(notes, list(div(class = "note",
        "The model treats a 2-lap and a 3-lap wait as one group, as the report does (3-lap cases are few), so both give the same answer.")))
    if (input$gap < s$lo || input$gap > s$hi)
      notes <- c(notes, list(div(class = "note", sprintf(
        "No training pair had a gap below %.2f s or above %.2f s with this response, so this is an extrapolation.", s$lo, s$hi))))
    outside <- FEATURES$label[vapply(FEATURES$column, function(col) {
      r <- EX[[input$outcome]]$ranges[column == col]; v <- values()[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1))]
    used <- EX[[input$outcome]]$models[[input$model]]$spec$numeric
    outside <- outside[FEATURES$column[match(outside, FEATURES$label)] %in% used]
    if (length(outside))
      notes <- c(notes, list(div(class = "note", paste0("Unusual setting (outside 90% of training pairs): ",
                                                         paste(outside, collapse = "; "), "."))))
    if (input$model == "baseline_gap_v1")
      notes <- c(notes, list(div(class = "note", "The gap-only model ignores the race situation sliders.")))
    unsupported <- FALSE
    if ("cars_between_at_ref" %in% used) {
      cars <- values()$cars_between_at_ref
      most <- max_cars_near(EX, input$outcome, input$gap)
      if (!is.na(most) && cars > most) {
        unsupported <- TRUE
        notes <- c(notes, list(div(class = "note strong", sprintf(paste(
          "No past pit cycle within 0.5 s of this gap had %d cars between (the most was %d), so this number has no data behind it.",
          "Several cars rarely fit inside a small gap."), round(cars), most))))
      } else if (cars >= 1)
        notes <- c(notes, list(div(class = "note", paste(
          "Cars between: in past races one car made no clear difference, and two or more helped, mostly at gaps above 3 s.",
          "The model adds the same step for every car, so read this change as rough."))))
    }
    if (input$model != "baseline_gap_v1") {
      nn <- nearest_pair(EX, input$outcome, input$model, input$gap, values())
      if (nn$distance > nn$limit) {
        unsupported <- TRUE
        notes <- c(notes, list(div(class = "note strong", paste(
          "This combination of settings is unlike any past pit cycle (further from the nearest one than 99% of real cycles are),",
          "even if each slider on its own is in range. The model is guessing here."))))
      }
    }
    boot <- if (nrow(BOOT) && is_plain() && abs(input$gap * 10 - round(input$gap * 10)) < 1e-9)
      BOOT[model_id == input$model & outcome == input$outcome & delay_group == g & abs(gap_sec - input$gap) < 1e-9]
    stat <- function(k, v) div(class = "stat", div(class = "k", k), div(class = "v", v))
    side <- list(stat("Approx. 95% fit interval (race SD fixed)", paste(pct(pt$lo), "to", pct(pt$hi))))
    if (length(boot) && nrow(boot) == 1)
      side <- c(side, list(stat("Report's range (1,000 resampled sets of races)", paste(pct(boot$p_lo), "to", pct(boot$p_hi)))))
    if (!is_plain() && input$model != "baseline_gap_v1") {
      base <- scenario_point(EX, input$outcome, input$model, input$gap, g)$p
      d <- round(100 * (pt$p - base))
      cls <- if (d > 0) "up" else if (d < 0) "down" else "flat"
      side <- c(side, list(div(class = "stat", div(class = "k", "Against the plain pair"),
        span(class = paste("chip", cls), sprintf("%s%d pts", if (d > 0) "+" else "", d)))))
    }
    side <- c(side, list(stat(sprintf("Past races, gap %.1f to %.1f s", max(obs$lo, 0), obs$hi),
      if (obs$n) sprintf("%d of %d complete pairs kept the place (%s); %d missing of %d total; %d races",
                        obs$kept, obs$n, pct(obs$kept / obs$n), obs$missing, obs$total, obs$races)
      else sprintf("No complete pairs; %d missing of %d total", obs$missing, obs$total))))
    w <- function(x) sprintf("%.1f%%", 100 * min(max(x, 0), 1))
    tagList(
      div(class = "hero",
        div(class = "hero-main",
          div(class = "eyebrow", sprintf("From %.2f s behind, rival stops %s later", input$gap,
                                         if (as.integer(input$response) == 1) "1 lap" else paste(input$response, "laps"))),
          div(class = if (unsupported) "big unsupported" else "big", style = paste0("color:", col), pct(pt$p)),
          div(class = "big-sub", if (input$outcome == "success_common_h3")
            "chance of being ahead at your stop lap + 4 and every boundary through lap + 7"
            else "chance of being ahead at the later out-lap and every boundary through 3 more laps"),
          div(class = "gauge",
              div(class = "range", style = sprintf("left:%s; width:%s; background:%s", w(pt$lo), w(pt$hi - pt$lo), col)),
              div(class = "fill", style = sprintf("width:%s; background:%s", w(pt$p), col)),
              div(class = "tick", style = "left:25%"), div(class = "tick", style = "left:50%"), div(class = "tick", style = "left:75%")),
          div(class = "gauge-scale", span(style = "left:0%; transform:none", "0%"), span(style = "left:25%", "25%"),
              span(style = "left:50%", "50%"), span(style = "left:75%", "75%"), span(style = "left:100%; transform:translateX(-100%)", "100%"))),
        div(class = "hero-side", side)),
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
      p <- p + geom_line(data = pc, aes(gap_sec, p, linetype = "Plain pair, same response"), colour = col) +
        scale_linetype_manual(values = c("Plain pair, same response" = "22"), name = NULL)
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
      span(span(class = "dot", style = paste0("background:", GROUP_COLOUR[[g]])), c(d1 = "Rival 1 lap later", d23 = "Rival 2 or 3 laps later")[[g]]),
      tags$b(crossing_description(cs[[g]], k)))
    tile <- function(title, k) div(class = "tile", div(class = "k", title), lapply(names(cs), line, k = k))
    div(class = "tiles", tile("Chance falls below 50% at a gap of", "p50"), tile("Chance falls below 25% at a gap of", "p25"))
  })

  output$swings <- renderPlot({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (!nrow(sw)) return(ggplot() + annotate("text", 0, 0, label = "The gap-only model uses no other input.") + theme_void())
    fmt <- function(col, v) if (FEATURES[column == col, integer]) format(round(v)) else format(signif(v, 3))
    sw[, label := sprintf("%s\n%s to %s", swing_label(column, label), mapply(fmt, column, low_value), mapply(fmt, column, high_value))]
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
    e <- EX[[input$outcome]]
    tags$details(class = "about", tags$summary("About this model"),
      p(sprintf(paste(
        "The model is a logistic regression with a separate starting level for each race, fitted on %d pit cycles from %d races",
        "(2018 to 2023, core pairs only). The chance shown is for a new race, averaging over how undercut-friendly races are.",
        "The approximate 95%% fit interval holds the race SD fixed and omits its estimation uncertainty.",
        "It is not a prediction interval or a simultaneous band. The report's pointwise bands use 1,000 whole-race refits;",
        "the app also shows them when the inputs match the selected outcome's plain-pair grid point."),
        e$n_pairs, e$n_races)),
      p("Only the gap, the rival's delay and recent pace hold up when the model is tested on seasons it did not see.",
        "Cars between matters as a step at two cars, not as a steady trend, and the inputs marked 'weak evidence' are not",
        "confirmed. In those checks the model's chances were also somewhat too extreme, and undercuts worked less often in",
        "2022 and 2023 (about 18% to 20%) than in 2018 to 2021 (about 26%), which the model does not account for."),
      p("The chance is an association learnt from past races, not a promise: it cannot see tyre compounds, team orders or a",
        "safety car later in the stint. Held-out 2024 to 2026 results are not used here."))
  })
}

shinyApp(ui, server)
