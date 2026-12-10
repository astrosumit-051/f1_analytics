# test_pitwall.R: checks for the Pit Wall Assistant (issue #68).
#
#   Rscript R/pitwall/test_pitwall.R
#
# Uses only committed files (no raw data, no model fit), so it runs in a second.
# It checks that the chances in the demo are the frozen model's, that the decision-lap
# inputs are the pairs table's, and that the page is one offline file.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
suppressPackageStartupMessages(library(jsonlite))

DIR <- file.path(ROOT, "R", "pitwall")
passed <- 0L
check <- function(ok, what) {
  if (!isTRUE(ok)) stop("FAILED: ", what, call. = FALSE)
  passed <<- passed + 1L
  cat("ok  ", what, "\n")
}

d <- fromJSON(file.path(DIR, "data", "pitwall_2025.json"), simplifyVector = FALSE)
B <- d$battles
pairs <- read_pairs()   # 2025 outcomes blanked: only ids and features are compared
core25 <- pairs[in_core == 1 & year == 2025]
frozen <- fread(file.path(R_OUT, "frozen", "predictions.csv"))[model_id == "final_v1" & outcome == "success_h3"]
ids <- vapply(B, `[[`, "", "id")

check(setequal(ids, core25$battle_id) && !anyDuplicated(ids), "one battle per 2025 core pair (130)")
check(d$meta$model == "final_v1" && d$meta$outcome == "success_h3", "frozen final_v1, primary outcome")

ref_of <- function(b) b$laps[[which(vapply(b$laps, `[[`, 0L, "lap") == b$ref_lap)]]
num <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
mine <- vapply(B, function(b) { r <- ref_of(b); if (b$delay == 1) num(r$p_d1) else num(r$p_d23) }, 0)
want <- frozen$p_success[match(ids, frozen$battle_id)]
check(max(abs(mine - want)) < 1e-6, "decision-lap chance equals R/output/frozen/predictions.csv (actual rival response)")
check(all(abs(vapply(B, function(b) b$frozen_p, 0) - want) < 1e-9), "stored frozen_p equals the frozen file")

# Decision-lap inputs equal the pairs table's features.
p <- core25[match(ids, battle_id)]
feat <- function(name) vapply(B, function(b) num(ref_of(b)$feat[[name]]), 0)
same <- function(a, b) all((is.na(a) & is.na(b)) | abs(a - b) < 1e-3)
check(same(vapply(B, function(b) num(ref_of(b)$gap), 0), p$gap_before_sec), "gap at the decision lap = gap_before_sec")
for (f in c("tyre_age_diff", "cars_between_at_ref", "rejoin_traffic_cars", "recent_pace_diff_sec", "track_temp_c"))
  check(same(feat(f), p[[f]]), sprintf("%s at the decision lap = pairs.csv", f))

# The blend is a weighted mean of the two rival responses, with the training share.
w <- d$meta$share_d1
bl <- unlist(lapply(B, function(b) lapply(b$laps, function(l) if (!is.null(l$p)) c(l$p, l$p_d1, l$p_d23)))) |> matrix(ncol = 3, byrow = TRUE)
check(all(bl >= 0 & bl <= 1), "every chance is between 0 and 1")
check(max(abs(bl[, 1] - (w * bl[, 2] + (1 - w) * bl[, 3]))) < 2e-6, "main chance = training-share blend of the two responses")
check(w > 0.4 && w < 0.7, "share of one-lap responses is plausible")

# Chances only where the model applies: before the stop, 0 < gap <= 6 s.
ok_lap <- unlist(lapply(B, function(b) lapply(b$laps, function(l)
  is.null(l$p) || (l$lap <= b$ref_lap && num(l$gap) > 0 && num(l$gap) <= 6))))
check(all(ok_lap), "no chance after the decision lap or outside the 0-6 s gap range")
check(all(vapply(B, function(b) max(vapply(b$laps, `[[`, 0L, "lap")) <= b$comparison_lap + 3, TRUE)),
      "replay stops at the 3-lap horizon")
check(all(vapply(B, function(b) !is.null(ref_of(b)$p), TRUE)), "every battle has a chance at its decision lap")

# The page: one offline file holding exactly this data.
html <- readChar(file.path(DIR, "pit_wall_assistant.html"), file.size(file.path(DIR, "pit_wall_assistant.html")), useBytes = TRUE)
check(!grepl("<script[^>]+src=|<link[^>]+href=|https?://(?!www\\.w3\\.org/2000/svg)", html, perl = TRUE),
      "page loads nothing from the network")
check(!grepl("/*__DATA__*/", html, fixed = TRUE), "data placeholder filled")
emb <- regmatches(html, regexpr('(?s)<script id="pitwall-data" type="application/json">.*?</script>', html, perl = TRUE))
emb <- sub('^<script[^>]*>', "", sub("</script>$", "", emb))
Encoding(emb) <- "UTF-8"   # the page is UTF-8 whatever the session locale
check(identical(fromJSON(emb, simplifyVector = FALSE), d), "embedded data equals data/pitwall_2025.json (rebuild with build_page.R)")

# Support table behind the "read this chance as rough" note (issue #76).
source(file.path(DIR, "build_page.R"))
sup_html <- regmatches(html, regexpr('(?s)<script id="pitwall-support" type="application/json">.*?</script>', html, perl = TRUE))
sup_html <- fromJSON(sub('^<script[^>]*>', "", sub("</script>$", "", sup_html)))
sup <- support_table(pairs)
check(!grepl("/*__SUPPORT__*/", html, fixed = TRUE) && sup_html$pairs == sup$pairs &&
        identical(as.integer(sup_html$max_cars_near_gap), sup$max_cars_near_gap), "support table embedded and current")
check(sup$pairs == nrow(pairs[in_core == 1 & year <= 2024]) && sup$max_cars_near_gap[sup$gap_grid == 0.5] == 1,
      "support table built from the 2018-2024 fitting pairs; at most 1 car between near a 0.5 s gap")

cat(sprintf("\n%d checks passed\n", passed))
