# build_page.R: write the Pit Wall Assistant page (issue #68).
#
#   Rscript R/pitwall/build_page.R
#
# Puts R/pitwall/data/pitwall_2025.json inside R/pitwall/template.html and writes
# R/pitwall/pit_wall_assistant.html: one file with no external scripts, fonts or
# network calls, so it opens offline by double-clicking it (no R needed in class).
# Run R/pitwall/build_data.R first if the data file is missing. Reads no outcome
# column itself; the reveal values were put in the data file by build_data.R.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

PITWALL_DIR <- file.path(ROOT, "R", "pitwall")

build_pitwall_page <- function(data = file.path(PITWALL_DIR, "data", "pitwall_2025.json"),
                               template = file.path(PITWALL_DIR, "template.html"),
                               out = file.path(PITWALL_DIR, "pit_wall_assistant.html")) {
  if (!file.exists(data)) stop("No data file; run Rscript R/pitwall/build_data.R <raw path> first.")
  # Work on bytes, so the UTF-8 text (race names, symbols) passes through unchanged
  # whatever the R session's locale is.
  bytes_of <- function(path) readChar(path, file.size(path), useBytes = TRUE)
  json <- gsub("</", "<\\/", bytes_of(data), fixed = TRUE, useBytes = TRUE)   # keep the JSON from closing its <script> tag
  page <- bytes_of(template)
  parts <- strsplit(page, "/*__DATA__*/", fixed = TRUE, useBytes = TRUE)[[1]]
  stopifnot(length(parts) == 2)
  writeBin(charToRaw(paste0(parts[1], json, parts[2])), out)
  msg("wrote %s (%.0f KB)", out, file.size(out) / 1024)
  invisible(out)
}

if (sys.nframe() == 0) build_pitwall_page()
