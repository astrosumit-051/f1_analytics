# pitwall_tab.R: the dashboard's Pit Wall tab, in Shiny (issue #82).
#
# Replays the 130 core pit battles of 2025 lap by lap with the frozen final_v1. On every
# lap before the stop it gives the race engineer's call for "box at the end of this lap":
# box now (50% or more), marginal (25 to 50%) or stay out (under 25%). Reveal plays out
# the stops and shows what happened in that one battle.
#
# Data: the CSV files in R/pitwall/data/, written by R/pitwall/build_data.R (read with
# R/pitwall/pitwall_data.R). Until #82 this tab was an iframe of a standalone HTML page
# that read the same values from JSON; the look and every number are the same.
#
# Held-out season (D-020): the battle list is ordered by race and lap, never by result.
# A battle's recorded result is read from results_2025.csv only after its Reveal, and only
# that battle's row. Nothing here computes a 2025 rate or score.

source(file.path(ROOT, "R", "pitwall", "pitwall_data.R"), local = TRUE)

PW <- read_pitwall()
PW_SUPPORT <- support_table()
PW_COL <- c(chaser = "#2563eb", leader = "#ea580c", good = "#15803d", warning = "#b45309", critical = "#b91c1c",
            text = "#18181b", muted = "#71717a", faint = "#a1a1aa", grid = "#ececef", line = "#e4e4e7",
            card = "#ffffff", soft = "#f1f1f3", accent = "#e10600")
PW_COMPOUND <- list(SOFT = c("S", "#e5484d"), MEDIUM = c("M", "#eab308"), HARD = c("H", "#a1a1aa"),
                    INTERMEDIATE = c("I", "#16a34a"), WET = c("W", "#2563eb"))
PW_STATUS <- c(stop = "another pit stop in the follow-up laps", neutralised = "a safety car or virtual safety car",
               wet = "rain", retired = "a retirement", missing_timing = "missing timing")
PW_STEP_MS <- 900; PW_REVEAL_MS <- 1100
`%||%` <- function(a, b) if (is.null(a)) b else a

#' Whole percent, halves rounded up (as the class page did).
pw_pct <- function(p) if (length(p) != 1 || is.na(p)) "n/a" else paste0(floor(100 * p + 0.5), "%")
pw_sign <- function(v) if (!is.na(v) && v > 0) "+" else ""

#' Battle picker label: decision lap, the two cars and the gap at the call.
pw_battle_label <- function(b) {
  g <- PW$laps[battle_id == b$battle_id & lap == b$ref_lap, gap]
  sprintf("Lap %d \u00b7 %s behind %s \u00b7 %.1f s", b$ref_lap, b$chaser_code, b$leader_code, g)
}
PW_RACES <- unique(PW$battles[, .(event_id, round, race)])[order(round)]
pw_battles_of <- function(ev) {
  b <- PW$battles[event_id == ev]
  setNames(b$battle_id, vapply(seq_len(nrow(b)), function(i) pw_battle_label(b[i]), ""))
}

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

# ------------------------------------------------------------------------------ look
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

pitwall_ui <- nav_panel("Pit Wall", value = "pitwall", class = "pitwall-pane",
  tags$head(tags$style(HTML(PITWALL_STYLE)), tags$script(HTML(PITWALL_SCRIPT))),
  div(class = "pw",
    div(class = "pw-head",
      selectInput("pw_race", NULL, choices = setNames(PW_RACES$event_id, sub(" Grand Prix", " GP", PW_RACES$race)), selectize = FALSE),
      selectInput("pw_battle", NULL, choices = pw_battles_of(PW_RACES$event_id[1]), selectize = FALSE),
      pw_button("pw_shuffle", "Shuffle", "ghost", "Pick a random battle (S)"),
      tags$button(class = "pw-btn help ghost", title = "Keyboard shortcuts", `aria-label` = "Keyboard shortcuts",
                  onclick = "$('#pw-keys').toggleClass('show')", "?")),
    div(class = "pw-top",
      uiOutput("pw_call", class = "pcard pw-call-wrap", style = "padding:0"),
      div(class = "pcard pw-track",
        uiOutput("pw_phase", class = "pw-phase"),
        plotOutput("pw_strip", height = "150px"),
        uiOutput("pw_feats", class = "pw-feats"))),
    div(class = "pcard pw-chart",
      div(class = "pw-chart-head", uiOutput("pw_chart_title", inline = TRUE), uiOutput("pw_hover", inline = TRUE, class = "pw-hover"),
          seg("pw_mode", c("Chance" = "chance", "Gap" = "gap"), "chance", inline = TRUE)),
      plotOutput("pw_chart", height = "calc(100vh - 620px)", click = "pw_chart_click",
                 hover = hoverOpts("pw_chart_hover", delay = 60, delayType = "throttle"))),
    div(class = "pw-controls",
      pw_button("pw_prev", "&#9664;", title = "Previous lap (Left arrow)"),
      pw_button("pw_play", "&#9654; Play", title = "Play or pause (Space)"),
      pw_button("pw_next", "&#9654;", title = "Next lap (Right arrow)"),
      sliderInput("pw_lap", NULL, min = 1, max = 2, value = 1, step = 1, ticks = FALSE, width = "100%"),
      pw_button("pw_reveal", "Reveal", "primary", "Play out what happened (R)")),
    div(class = "pw-foot",
      span(HTML(sprintf("<b>final_v1</b>, frozen before 2025, fitted on %d pit battles, 2018 to 2024", PW$meta$fit_pairs))),
      span(HTML("Box now &ge; 50% &middot; marginal 25&ndash;50% &middot; stay out &lt; 25%")),
      span(title = paste("Locked 2025 test, primary outcome. The gap, the rival's response and recent pace hold up in past seasons;",
                         "inputs marked weak are not confirmed."),
           "Ran optimistic in 2025: about 23% predicted, 16.7% happened"))),
  div(class = "pw-keys", id = "pw-keys", HTML(paste(
    "<kbd>&larr;</kbd><kbd>&rarr;</kbd> step a lap<br><kbd>Space</kbd> play<br><kbd>R</kbd> reveal<br>",
    "<kbd>N</kbd> next battle<br><kbd>S</kbd> shuffle"))))

# ------------------------------------------------------------------------------ server
pitwall_server <- function(input, output, session) {
  start <- PW$battles$battle_id[1]
  bid <- reactiveVal(start); lap <- reactiveVal(NA_integer_); revealed <- reactiveVal(FALSE)
  playing <- reactiveVal(0)          # milliseconds between laps, 0 when paused
  started <- Sys.time()              # when play last started or stepped
  pushed <- integer()                # lap values sent to the slider, so their echo is not taken as a drag

  battle <- reactive(PW$battles[battle_id == bid()])
  laps <- reactive(PW$laps[battle_id == bid()])
  row_of <- function(k) laps()[lap == k]
  lap_min <- reactive(min(laps()$lap))
  lap_max <- reactive(if (revealed()) max(laps()$lap) else battle()$ref_lap)

  set_slider <- function(k = lap(), min = isolate(lap_min()), max = isolate(lap_max())) {
    # Only a change comes back as an input event, so only a change is remembered.
    if (!identical(as.integer(isolate(input$pw_lap)), as.integer(k))) pushed <<- c(pushed, k)
    updateSliderInput(session, "pw_lap", min = min, max = max, value = k)
  }
  set_lap <- function(k) { lap(k); set_slider(k) }
  stop_play <- function() { playing(0); updateActionButton(session, "pw_play", label = HTML("&#9654; Play")) }
  start_play <- function(ms) { started <<- Sys.time(); playing(ms); updateActionButton(session, "pw_play", label = HTML("&#10074;&#10074; Pause")) }

  choose <- function(id) {
    stop_play(); revealed(FALSE); bid(id)
    b <- PW$battles[battle_id == id]; first <- min(PW$laps[battle_id == id, lap])
    k <- b$ref_lap - min(6, b$ref_lap - first)     # start a few laps before the call
    lap(k)
    if (!identical(input$pw_race, b$event_id)) updateSelectInput(session, "pw_race", selected = b$event_id)
    updateSelectInput(session, "pw_battle", choices = pw_battles_of(b$event_id), selected = id)
    set_slider(k, first, b$ref_lap)
  }
  step <- function(d) {
    k <- lap() + d
    if (k < lap_min() || k > lap_max()) { stop_play(); return(FALSE) }
    set_lap(k); TRUE
  }
  reveal <- function() {
    if (revealed()) return()
    stop_play(); revealed(TRUE); b <- battle()
    lap(b$ref_lap); set_slider(b$ref_lap, lap_min(), max(laps()$lap))
    start_play(PW_REVEAL_MS)
  }
  play <- function() {
    if (playing() > 0) return(stop_play())
    if (lap() >= lap_max()) set_lap(lap_min())
    start_play(PW_STEP_MS)
  }

  # Start on the first battle, or on ?battle=<id>.
  observeEvent(TRUE, {
    want <- parseQueryString(session$clientData$url_search %||% "")$battle
    choose(if (length(want) && want %in% PW$battles$battle_id) want else start)
  }, once = TRUE)

  observeEvent(input$pw_race, {
    if (identical(battle()$event_id, input$pw_race)) return()
    choose(PW$battles[event_id == input$pw_race]$battle_id[1])
  }, ignoreInit = TRUE)
  observeEvent(input$pw_battle, if (!identical(input$pw_battle, bid()) && input$pw_battle %in% PW$battles$battle_id) choose(input$pw_battle),
               ignoreInit = TRUE)
  observeEvent(input$pw_lap, {
    k <- as.integer(input$pw_lap)
    hit <- match(k, pushed)
    if (!is.na(hit)) { pushed <<- pushed[-seq_len(hit)]; return() }   # our own update coming back
    if (is.na(lap()) || k == lap()) return()
    stop_play(); lap(k)
  }, ignoreInit = TRUE)
  observeEvent(input$pw_prev, { stop_play(); step(-1) })
  observeEvent(input$pw_next, { stop_play(); step(1) })
  observeEvent(input$pw_play, play())
  observeEvent(input$pw_reveal, reveal())
  observeEvent(input$pw_shuffle, choose(sample(PW$battles$battle_id, 1)))
  observeEvent(input$pw_key, {
    switch(input$pw_key,
      arrowleft = { stop_play(); step(-1) }, arrowright = { stop_play(); step(1) }, " " = play(), r = reveal(),
      n = choose(PW$battles$battle_id[match(bid(), PW$battles$battle_id) %% nrow(PW$battles) + 1]),
      s = choose(sample(PW$battles$battle_id, 1)))
  })
  observeEvent(input$pw_chart_click, {
    k <- round(input$pw_chart_click$x)
    if (k >= lap_min() && k <= lap_max()) { stop_play(); set_lap(k) }
  })
  # One lap per tick while playing; the first step comes one interval after Play.
  observe({
    ms <- playing(); req(ms > 0)
    invalidateLater(ms)
    isolate(if (1000 * as.numeric(difftime(Sys.time(), started, units = "secs")) >= ms - 100) { started <<- Sys.time(); step(1) })
  })
  observeEvent(revealed(), session$sendCustomMessage("pw-disable", list(id = "pw_reveal", disabled = revealed())))

  # The lap whose call is shown: this lap before the stop, the decision lap after it.
  shown <- reactive({ req(!is.na(lap())); b <- battle(); row_of(if (lap() <= b$ref_lap) lap() else b$ref_lap) })

  output$pw_call <- renderUI({
    req(!is.na(lap())); b <- battle(); s <- shown()
    k <- lap(); decision <- k <= b$ref_lap
    cl <- pitwall_call(s$p); colour <- PW_COL[[cl$key]]
    tip <- if (is.na(s$p)) (if (!is.na(s$note) && nzchar(s$note)) paste("Model not used:", s$note) else "")
           else if (identical(s$note, "not green")) "Flags out this lap: the model knows green-flag laps only" else ""
    trust <- trust_note(s, PW_SUPPORT)
    last <- max(laps()$lap)
    div(class = paste("pw-call", if (!decision) "dim"), style = "padding:18px 20px; height:100%", `aria-live` = "polite",
      if (k >= b$ref_lap) div(class = "pw-realcall", "Real call"),
      if (revealed() && k == last) pw_result_card(b, row_of(b$ref_lap)),
      div(class = "eb", "If ", tags$b(b$chaser_code), " boxes after lap ", s$lap),
      div(class = "pw-verdict", title = tip, span(class = "dot", style = paste0("background:", colour)),
          span(class = "word", style = paste0("color:", colour), cl$word)),
      div(class = "pw-chance", div(class = "num", pw_pct(s$p)), div(class = "of", "chance the undercut sticks")),
      div(class = "pw-bullet", div(class = "fill", style = sprintf("width:%.4f%%; background:%s", if (is.na(s$p)) 0 else 100 * s$p, colour))),
      div(class = "pw-scale", span(style = "left:12.5%", "stay out"), span(style = "left:37.5%", "marginal"), span(style = "left:75%", "box now")),
      div(class = "pw-split", title = sprintf("The big number blends the two as often as they happened in 2018 to 2023 (%s of rivals pitted the next lap).",
                                              pw_pct(PW$meta$share_d1)),
          "Rival pits next lap ", tags$b(pw_pct(s$p_d1)), HTML(" &middot; waits 2&ndash;3 laps "), tags$b(pw_pct(s$p_d23))),
      if (!is.null(trust)) span(class = paste("pw-trust", trust$level), title = trust$text, paste(trust$short, "\u24d8")))
  })

  output$pw_phase <- renderUI({ req(!is.na(lap())); pw_phase(battle(), lap()) })

  output$pw_feats <- renderUI({
    req(!is.na(lap())); s <- shown()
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
  })

  output$pw_strip <- renderPlot({ req(!is.na(lap())); pw_strip_plot(battle(), row_of(lap()), lap()) }, res = 96, bg = "transparent")

  output$pw_chart_title <- renderUI({
    if (identical(input$pw_mode, "gap")) tags$h3("Gap ", tags$small(HTML("&middot; seconds ahead (+) or behind (&minus;) the rival")))
    else tags$h3("Chance, lap by lap ", tags$small(HTML("&middot; if the chaser boxed after that lap")))
  })
  chart_data <- reactive({ req(!is.na(lap())); pw_chart_data(battle(), laps(), lap(), revealed(), input$pw_mode %||% "chance") })
  output$pw_chart <- renderPlot(pw_chart_plot(chart_data(), battle(), lap()), res = 96, bg = "transparent")
  output$pw_hover <- renderUI({
    h <- input$pw_chart_hover; d <- chart_data()
    if (is.null(h)) return(NULL)
    k <- round(h$x); p <- d$pts[k_ == k & k_ <= d$until]
    if (!nrow(p)) return(NULL)
    v <- if (is.na(p$v)) "n/a" else if (d$mode == "chance") pw_pct(p$v)
         else sprintf("%s %.2f s", if (p$v >= 0) "ahead by" else "behind by", abs(p$v))
    span("Lap ", k, ": ", tags$b(v), if (!is.na(p$note) && nzchar(p$note)) paste(" \u00b7", p$note))
  })
  invisible(environment())   # the reactives, for the tests
}

#' The Reveal card: this battle's recorded result, read now and for this battle only (D-020).
pw_result_card <- function(b, ref) {
  res <- pitwall_result(b$battle_id)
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
