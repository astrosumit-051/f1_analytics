# build_page.R: write the Pit Wall Assistant page (issue #68).
#
#   Rscript R/pitwall/build_page.R
#
# Puts R/pitwall/data/pitwall_2025.json inside R/pitwall/template.html and writes
# R/pitwall/pit_wall_assistant.html: one file with no external scripts or network
# calls, so it opens offline by double-clicking it (no R needed in class). The Geist
# fonts are inlined from R/dashboard/www/fonts.
# Run R/pitwall/build_data.R first if the data file is missing. Reads no outcome
# column itself; the reveal values were put in the data file by build_data.R.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

PITWALL_DIR <- file.path(ROOT, "R", "pitwall")

#' Where the frozen model has data: its 2018-2024 core fitting pairs (features only, no
#' outcome is read). For each gap on a 0.1 s grid, the most cars between seen within
#' 0.5 s of it; for the continuous inputs, the 1st and 99th percentiles. The page uses
#' these to warn when a lap is outside what the model saw (issue #76).
support_table <- function(pairs = read_pairs()) {
  fit_rows <- pairs[in_core == 1 & year <= 2024]
  gaps <- round(seq(0, 6, by = 0.1), 1)
  cols <- c("tyre_age_diff", "recent_pace_diff_sec", "track_temp_c", "overtaking_difficulty", "circuit_pitlane_median_sec")
  list(
    source = "2018-2024 core pairs (the frozen model's fitting rows), features only",
    pairs = nrow(fit_rows),
    gap_grid = gaps,
    max_cars_near_gap = vapply(gaps, function(g) {
      v <- fit_rows[abs(gap_before_sec - g) <= 0.5, cars_between_at_ref]
      if (length(v)) as.integer(max(v)) else 0L
    }, 0L),
    range = lapply(setNames(cols, cols), function(col) {
      v <- as.numeric(fit_rows[[col]]); v <- v[!is.na(v)]
      unname(quantile(v, c(0.01, 0.99)))
    }))
}

#' The dashboard's Geist fonts (SIL Open Font License, R/dashboard/www/fonts) as CSS with
#' the font files inlined, so the page stays one offline file. Empty if the fonts are missing;
#' the page then falls back to system fonts.
font_faces <- function(dir = file.path(ROOT, "R", "dashboard", "www", "fonts")) {
  face <- function(family, file) {
    path <- file.path(dir, file)
    if (!file.exists(path)) return("")
    b64 <- jsonlite::base64_enc(readBin(path, "raw", file.size(path)))
    sprintf("@font-face { font-family: '%s'; src: url(data:font/woff2;base64,%s) format('woff2'); font-weight: 100 900; font-display: swap; }",
            family, gsub("\n", "", b64))
  }
  paste(face("Geist", "Geist-Variable.woff2"), face("Geist Mono", "GeistMono-Variable.woff2"), sep = "\n")
}

build_pitwall_page <- function(data = file.path(PITWALL_DIR, "data", "pitwall_2025.json"),
                               template = file.path(PITWALL_DIR, "template.html"),
                               out = file.path(PITWALL_DIR, "pit_wall_assistant.html")) {
  if (!file.exists(data)) stop("No data file; run Rscript R/pitwall/build_data.R <raw path> first.")
  # Work on bytes, so the UTF-8 text (race names, symbols) passes through unchanged
  # whatever the R session's locale is.
  bytes_of <- function(path) readChar(path, file.size(path), useBytes = TRUE)
  json <- gsub("</", "<\\/", bytes_of(data), fixed = TRUE, useBytes = TRUE)   # keep the JSON from closing its <script> tag
  page <- bytes_of(template)
  page <- sub("/*__FONTS__*/", font_faces(), page, fixed = TRUE, useBytes = TRUE)
  support <- jsonlite::toJSON(support_table(), auto_unbox = TRUE, digits = 6)
  parts <- strsplit(page, "/*__SUPPORT__*/", fixed = TRUE, useBytes = TRUE)[[1]]
  stopifnot(length(parts) == 2)
  page <- paste0(parts[1], support, parts[2])
  parts <- strsplit(page, "/*__DATA__*/", fixed = TRUE, useBytes = TRUE)[[1]]
  stopifnot(length(parts) == 2)
  writeBin(charToRaw(paste0(parts[1], json, parts[2])), out)
  msg("wrote %s (%.0f KB)", out, file.size(out) / 1024)
  invisible(out)
}

if (sys.nframe() == 0) build_pitwall_page()
