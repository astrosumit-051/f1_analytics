# setup.R: packages, paths, constants and helpers shared by every R step.
#
# The R code reproduces the Python analysis in this repository (DECISIONS D-017).
# It is a translation, not a redesign: every definition below matches the Python
# file named next to it, and R/compare.R checks the R results against the
# committed Python ones.

suppressPackageStartupMessages({
  library(data.table)  # fast CSV reading and grouped summaries
})

# ---------------------------------------------------------------- paths

#' The repository root: the first folder at or above `start` that holds DECISIONS.md.
find_root <- function(start = getwd()) {
  dir <- normalizePath(start, mustWork = TRUE)
  repeat {
    if (file.exists(file.path(dir, "DECISIONS.md"))) return(dir)
    parent <- dirname(dir)
    if (parent == dir) stop("Cannot find the repository root (no DECISIONS.md above ", start, ")")
    dir <- parent
  }
}

ROOT <- find_root()
R_OUT <- file.path(ROOT, "R", "output")          # everything the R code writes
R_DERIVED <- file.path(R_OUT, "derived")         # R's own copies of the handoff tables
SCHEMA <- file.path(ROOT, "contracts", "schema.csv")
dir.create(R_DERIVED, recursive = TRUE, showWarnings = FALSE)

# ---------------------------------------------------------------- definitions
# pipeline/build_pairs.py and contracts/README.md

MAX_DELAY <- 3          # stops at most three laps apart form a pair
MAX_GAP_SEC <- 10       # pairs are built up to a 10 s gap ...
CORE_MAX_GAP_SEC <- 6   # ... and the core cohort keeps gaps up to 6 s
COMMON_OFFSET <- MAX_DELAY + 1   # common lap = chaser's stop lap + 4
DRY <- c("SOFT", "MEDIUM", "HARD", "SUPERSOFT", "ULTRASOFT", "HYPERSOFT", "SUPERHARD")
HARDNESS <- c("HYPERSOFT", "ULTRASOFT", "SUPERSOFT", "SOFT", "MEDIUM", "HARD", "SUPERHARD")
LAST_TRAIN_YEAR <- 2023

#' Season role, fixed in advance (DECISIONS D-003).
split_of <- function(year) {
  ifelse(year <= 2023, "train", ifelse(year == 2024, "tune", ifelse(year == 2025, "test", "transfer")))
}

#' Strategy label from the delay (leader's stop lap minus chaser's).
strategy_label <- function(d) {
  ifelse(d > 0, paste0("chaser_first_d", d),
         ifelse(d == 0, "same_lap", paste0("leader_first_d", -d)))
}

#' Delay group: one lap, two to three laps, same lap or leader first.
delay_group <- function(d) {
  ifelse(d == 1, "d1", ifelse(d > 1, "d23", ifelse(d == 0, "same_lap", "leader_first")))
}

# ---------------------------------------------------------------- holdout-safe loading

OUTCOME_COLS <- c("signed_gap_comparison_sec", "horizon3_status", "success_h0", "success_h3",
                  "success_h5", "success_common_h0", "success_common_h3")

#' Read a pairs table for analysis.
#'
#' The 2025 (test) and 2026 (transfer) outcomes were scored once by the locked runs
#' and must not be read again (CLAUDE.md holdout rules, D-017). This loader blanks
#' every outcome column on those rows as it reads the file, so no later R code can
#' compute a rate, score or plot from them. 2024 (tune) outcomes are kept only when
#' `keep_tune = TRUE`, which only the held-out step (issue #61, label `holdout`) uses.
read_pairs <- function(path = file.path(R_DERIVED, "pairs.csv"), keep_tune = FALSE) {
  p <- fread(path, na.strings = "NA", colClasses = list(character = c("battle_id", "event_id")))
  if (!all(c("year", "split") %in% names(p)) || anyNA(p$year) || anyNA(p$split) ||
      any(!p$year %in% 2018:2026) || any(p$split != split_of(p$year)))
    stop("Invalid year or season split; refusing to load outcomes.")
  locked <- p$split %in% c("test", "transfer") | (!keep_tune & p$split == "tune")
  for (col in intersect(OUTCOME_COLS, names(p))) p[locked, (col) := NA]
  p[]
}

# ---------------------------------------------------------------- output helpers

#' Write a table the way the Python pipeline does: NA for missing, no row names.
write_table <- function(df, path) {
  fwrite(df, path, na = "NA")
  invisible(path)
}

#' Round like numpy and pandas: scale, round half to even, scale back.
#' (R's round(x, 3) can differ from numpy on values a hair from a tie.)
np_round <- function(x, digits = 0) round(x * 10^digits) / 10^digits

#' Order and type columns as in contracts/schema.csv (pipeline/build_pairs.py to_contract).
#' Integers and 0/1 flags are rounded to whole numbers; floats to 3 decimals.
to_contract <- function(df, table_name) {
  schema <- fread(SCHEMA, colClasses = "character")
  spec <- schema[schema[["table"]] == table_name, ]   # (a bare `table` would mean the column)
  df <- as.data.frame(df)
  out <- data.frame(row.names = seq_len(nrow(df)))
  for (i in seq_len(nrow(spec))) {
    name <- spec$column[i]
    kind <- spec$type[i]
    v <- if (name %in% names(df)) df[[name]] else rep(NA, nrow(df))
    if (kind %in% c("int", "bool01")) v <- as.integer(round(as.numeric(v)))
    else if (kind == "float") v <- np_round(as.numeric(v), 3)
    out[[name]] <- v
  }
  as.data.table(out)
}

msg <- function(...) cat(sprintf(...), "\n", sep = "")

#' lapply over several processes where the system allows it (R_CORES, default all
#' cores but one). Used only for bootstrap draws, which are drawn before any fitting,
#' so the number of processes never changes a result.
CORES <- as.integer(Sys.getenv("R_CORES", max(1L, parallel::detectCores() - 1L)))
par_lapply <- function(X, FUN, cores = CORES) {
  if (cores > 1 && .Platform$OS.type == "unix") parallel::mclapply(X, FUN, mc.cores = cores, mc.preschedule = TRUE)
  else lapply(X, FUN)
}
