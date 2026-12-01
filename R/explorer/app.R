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
GROUP_COLOUR <- c(d1 = "#2a6fdb", d23 = "#d9480f")

pct <- function(p, digits = 0) ifelse(is.na(p), "n/a", paste0(formatC(100 * p, format = "f", digits = digits), "%"))
sec <- function(x) ifelse(is.na(x), "not reached", paste0(formatC(x, format = "f", digits = 2), " s"))

#' Where a feature's slider starts: the plain-pair value on the slider's step.
slider_plain <- function(col) {
  step <- FEATURES[column == col, step]
  round(RANGES[column == col]$plain / step) * step
}

feature_slider <- function(i) {
  f <- FEATURES[i]; r <- RANGES[column == f$column]
  div(class = "feature",
      sliderInput(f$column, f$label, min = r$min, max = r$max, value = slider_plain(f$column),
                  step = f$step, ticks = FALSE),
      div(class = "help", f$help))
}

ui <- fluidPage(
  tags$head(tags$style(HTML("
    body { font-family: -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif; }
    .headline { font-size: 52px; font-weight: 700; line-height: 1; margin: 6px 0 4px; }
    .subline { font-size: 15px; color: #444; margin-bottom: 4px; }
    .note { font-size: 13px; color: #6b5300; background: #fff6d6; padding: 6px 10px; border-radius: 4px; margin-top: 8px; }
    .help { font-size: 12px; color: #666; margin: -12px 0 12px; }
    .card { border: 1px solid #ddd; border-radius: 6px; padding: 14px 18px; margin-bottom: 14px; background: #fff; }
    .well h4 { margin-top: 18px; }
    table.cross { width: 100%; font-size: 14px; }
    table.cross td, table.cross th { padding: 4px 6px; border-bottom: 1px solid #eee; }
    .foot { font-size: 12px; color: #666; }
  "))),
  titlePanel("Undercut explorer: will the undercut stick?"),
  sidebarLayout(
    sidebarPanel(width = 4,
      h4("The pit cycle"),
      sliderInput("gap", "Your gap to the rival ahead when you pit (s)", min = 0.1, max = 6, value = 1,
                  step = 0.05, ticks = FALSE),
      radioButtons("response", "The rival pits", choices = RESPONSES, selected = 1, inline = TRUE),
      h4("The race situation"),
      p(class = "help", style = "margin-top:0",
        "Starts at the plain pair: no car between, average pace, tyres, circuit and weather."),
      lapply(seq_len(nrow(FEATURES)), feature_slider),
      actionButton("reset", "Reset to the plain pair"),
      h4("Model"),
      selectInput("model", NULL, choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS)),
      selectInput("outcome", "What counts as sticking", choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES))
    ),
    mainPanel(width = 8,
      div(class = "card", uiOutput("headline")),
      div(class = "card", plotOutput("curve", height = "380px")),
      fluidRow(
        column(5, div(class = "card", h4("Where the chance drops"), uiOutput("crossings"))),
        column(7, div(class = "card", h4("What moves it most, from here"),
            p(class = "help", style = "margin:0", "Each input from its 10th to its 90th percentile in training, the rest as set."),
            plotOutput("swings", height = "340px")))
      ),
      div(class = "card foot", uiOutput("about"))
    )
  )
)

server <- function(input, output, session) {
  # A slider sits on its step, so its starting position is the plain-pair value rounded
  # (23.2 s for 23.192 s, say). At that position the exact plain-pair value is used, so
  # the starting screen gives the report's numbers.
  values <- reactive(setNames(lapply(FEATURES$column, function(col) {
    if (isTRUE(abs(input[[col]] - slider_plain(col)) < 1e-9)) RANGES[column == col]$plain else input[[col]]
  }), FEATURES$column))
  group <- reactive(delay_group_of(input$response))

  observeEvent(input$reset, {
    for (i in seq_len(nrow(FEATURES))) {
      f <- FEATURES[i]
      updateSliderInput(session, f$column, value = slider_plain(f$column))
    }
  })

  point <- reactive(scenario_point(EX, input$outcome, input$model, input$gap, group(), values()))
  curves <- reactive(lapply(c(d1 = "d1", d23 = "d23"), function(g)
    scenario_curve(EX, input$outcome, input$model, g, values())))
  plain_curve <- reactive(scenario_curve(EX, input$outcome, input$model, group()))
  is_plain <- reactive(all(vapply(FEATURES$column, function(col)
    isTRUE(abs(input[[col]] - slider_plain(col)) < 1e-9), logical(1))))

  output$headline <- renderUI({
    pt <- point(); g <- group()
    s <- EX[[input$outcome]]$support[delay_group == g]
    obs <- observed_near(EX, input$outcome, input$gap, g)
    notes <- list()
    if (as.integer(input$response) > 1)
      notes <- c(notes, list(div(class = "note",
        "The model treats a 2-lap and a 3-lap wait as one group, as the report does (3-lap cases are few), so both give the same answer.")))
    if (input$gap < s$lo || input$gap > s$hi)
      notes <- c(notes, list(div(class = "note", sprintf(
        "No training pair had a gap below %.2f s or above %.2f s with this response, so this is an extrapolation.", s$lo, s$hi))))
    outside <- FEATURES$label[vapply(FEATURES$column, function(col) {
      r <- RANGES[column == col]; v <- input[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1))]
    used <- EX[[input$outcome]]$models[[input$model]]$spec$numeric
    outside <- outside[FEATURES$column[match(outside, FEATURES$label)] %in% used]
    if (length(outside))
      notes <- c(notes, list(div(class = "note", paste0("Unusual setting (outside 90% of training pairs): ",
                                                         paste(outside, collapse = "; "), "."))))
    if (input$model == "baseline_gap_v1")
      notes <- c(notes, list(div(class = "note", "The gap-only model ignores the race situation sliders.")))
    boot <- if (nrow(BOOT) && is_plain() && abs(input$gap * 10 - round(input$gap * 10)) < 1e-9)
      BOOT[model_id == input$model & outcome == input$outcome & delay_group == g & abs(gap_sec - input$gap) < 1e-9]
    boot_line <- if (length(boot) && nrow(boot) == 1) div(class = "subline", style = "font-size:13px; color:#666", sprintf(
      "Report's range for this plain pair, from refitting on 1,000 resampled sets of races: %s to %s.",
      pct(boot$p_lo), pct(boot$p_hi)))
    tagList(
      div(class = "subline", sprintf("From %.2f s behind, rival stops %s later:", input$gap,
                                     if (as.integer(input$response) == 1) "1 lap" else paste(input$response, "laps"))),
      div(class = "headline", style = paste0("color:", GROUP_COLOUR[[g]]), pct(pt$p)),
      div(class = "subline", sprintf(
        "chance the undercut sticks (you stay ahead for three laps). Likely range %s to %s.",
        pct(pt$lo), pct(pt$hi))),
      boot_line,
      div(class = "subline", style = "font-size:13px; color:#666", sprintf(
        "In the 2018 to 2023 races, %d pairs had this response and a gap of %.1f to %.1f s; %d of them (%s) kept the place.",
        obs$n, max(obs$lo, 0), obs$hi, obs$kept, if (obs$n) pct(obs$kept / obs$n) else "n/a")),
      notes)
  })

  output$curve <- renderPlot({
    cs <- rbindlist(curves()); g <- group()
    sel <- cs[delay_group == g]
    pc <- plain_curve()
    pt <- point()
    p <- ggplot() +
      geom_hline(yintercept = c(0.25, 0.5), linetype = "dotted", colour = "grey55") +
      geom_ribbon(data = sel, aes(gap_sec, ymin = lo, ymax = hi), fill = GROUP_COLOUR[[g]], alpha = 0.15) +
      geom_line(data = cs, aes(gap_sec, p, colour = delay_group, linewidth = delay_group == g)) +
      scale_linewidth_manual(values = c(`TRUE` = 1.6, `FALSE` = 0.7), guide = "none") +
      scale_colour_manual(values = GROUP_COLOUR, labels = GROUP_LABEL, name = NULL)
    if (!is_plain() && input$model != "baseline_gap_v1")
      p <- p + geom_line(data = pc, aes(gap_sec, p, linetype = "Plain pair, same response"), colour = GROUP_COLOUR[[g]]) +
        scale_linetype_manual(values = c("Plain pair, same response" = "dashed"), name = NULL)
    p + geom_vline(xintercept = input$gap, colour = "grey30") +
      geom_point(aes(x = input$gap, y = pt$p), size = 4, colour = GROUP_COLOUR[[g]]) +
      scale_x_continuous("Gap to the rival when you pit (s)", limits = c(0, 6), breaks = 0:6) +
      scale_y_continuous("Chance the undercut sticks", limits = c(0, 1), labels = function(x) pct(x)) +
      guides(colour = guide_legend(order = 1, override.aes = list(colour = unname(GROUP_COLOUR), linewidth = 1.2)),
             linetype = guide_legend(order = 2, override.aes = list(colour = "grey30"))) +
      theme_minimal(base_size = 14) + theme(legend.position = "top", panel.grid.minor = element_blank())
  })

  output$crossings <- renderUI({
    cs <- curves()
    row <- function(g) tags$tr(tags$td(style = paste0("color:", GROUP_COLOUR[[g]]), GROUP_LABEL[[g]]),
                               tags$td(sec(attr(cs[[g]], "crossings")[["p50"]])),
                               tags$td(sec(attr(cs[[g]], "crossings")[["p25"]])))
    tagList(
      p("The gap at which the chance falls below a half and below a quarter, with the situation as set."),
      tags$table(class = "cross", tags$tr(tags$th(""), tags$th("Below 50%"), tags$th("Below 25%")), row("d1"), row("d23")))
  })

  output$swings <- renderPlot({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (!nrow(sw)) return(ggplot() + annotate("text", 0, 0, label = "The gap-only model uses no other input.") + theme_void())
    fmt <- function(col, v) if (FEATURES[column == col, integer]) format(round(v)) else format(signif(v, 3))
    sw[, label := sprintf("%s\n%s to %s", label, mapply(fmt, column, low_value), mapply(fmt, column, high_value))]
    sw <- sw[order(abs(p_high - p_low))]
    sw[, label := factor(label, levels = label)]
    ggplot(sw, aes(y = label)) +
      geom_segment(aes(x = p_low, xend = p_high, yend = label), colour = "grey75", linewidth = 3) +
      geom_point(aes(x = p_low), colour = "#555555", size = 3) +
      geom_point(aes(x = p_high), colour = "#000000", size = 3, shape = 17) +
      geom_vline(xintercept = sw$p_now[1], colour = GROUP_COLOUR[[group()]]) +
      scale_x_continuous("Chance if only this input moves\n(circle: first value, triangle: second)",
                         labels = function(x) pct(x)) +
      labs(y = NULL) + theme_minimal(base_size = 12) + theme(panel.grid.minor = element_blank())
  })

  output$about <- renderUI({
    e <- EX[[input$outcome]]
    tagList(
      p(sprintf(paste(
        "The model is a logistic regression with a separate starting level for each race, fitted on %d pit cycles from %d races",
        "(2018 to 2023, core pairs only). The chance shown is for a new race, averaging over how undercut-friendly races are.",
        "The likely range comes from the fit's standard errors. The report's ranges come from refitting on 1,000 resampled",
        "sets of races and are usually a little wider; the app shows them too when the inputs match a point the report drew."),
        e$n_pairs, e$n_races)),
      p("The chance is an association learnt from past races, not a promise: it cannot see tyre compounds, team orders or a",
        "safety car later in the stint. Held-out 2024 to 2026 results are not used here."))
  })
}

shinyApp(ui, server)
