# test_pitwall.R: checks for the Pit Wall data (issues #68, #82).
#
#   Rscript R/pitwall/test_pitwall.R
#
# Uses only committed files (no raw data, no model fit), so it runs in a second.
# It checks that the chances in the demo are the frozen model's, that the decision-lap
# inputs are the pairs table's, and that the data are plain CSV files written by R.
# The Shiny tab itself is checked by R/dashboard/test_dashboard.R.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "pitwall", "pitwall_data.R"))

passed <- 0L
check <- function(ok, what) {
  if (!isTRUE(ok)) stop("FAILED: ", what, call. = FALSE)
  passed <<- passed + 1L
  cat("ok  ", what, "\n")
}

check(setequal(list.files(PITWALL_DATA_DIR), c("battles.csv", "laps.csv", "meta.csv", "results_2025.csv")),
      "data folder holds the four CSV files and nothing else (no JSON)")
pw <- read_pitwall()
B <- pw$battles; L <- pw$laps; meta <- pw$meta
pairs <- read_pairs()   # 2025 outcomes blanked: only ids and features are compared
core25 <- pairs[in_core == 1 & year == 2025]
frozen <- fread(file.path(R_OUT, "frozen", "predictions.csv"))[model_id == "final_v1" & outcome == "success_h3"]
ids <- B$battle_id

check(setequal(ids, core25$battle_id) && !anyDuplicated(ids), "one battle per 2025 core pair (130)")
check(meta$model == "final_v1" && meta$outcome == "success_h3", "frozen final_v1, primary outcome")
check(setequal(unique(L$battle_id), ids) && !anyDuplicated(L[, .(battle_id, lap)]), "every battle has its laps, one row per lap")
check(identical(B$battle_id, B[order(round, ref_lap)]$battle_id), "battle list ordered by race and decision lap (never by result)")

ref <- L[B[, .(battle_id, ref_lap)], on = .(battle_id, lap = ref_lap)]
mine <- ifelse(B$delay == 1, ref$p_d1, ref$p_d23)
want <- frozen$p_success[match(ids, frozen$battle_id)]
check(max(abs(mine - want)) < 1e-6, "decision-lap chance equals R/output/frozen/predictions.csv (actual rival response)")
check(all(abs(B$frozen_p - want) < 1e-9), "stored frozen_p equals the frozen file")

# Decision-lap inputs equal the pairs table's features.
p <- core25[match(ids, battle_id)]
same <- function(a, b) all((is.na(a) & is.na(b)) | abs(a - b) < 1e-3)
check(same(ref$gap, p$gap_before_sec), "gap at the decision lap = gap_before_sec")
for (f in c("tyre_age_diff", "cars_between_at_ref", "rejoin_traffic_cars", "recent_pace_diff_sec", "track_temp_c"))
  check(same(ref[[f]], p[[f]]), sprintf("%s at the decision lap = pairs.csv", f))

# The blend is a weighted mean of the two rival responses, with the training share.
w <- meta$share_d1
sc <- L[!is.na(p)]
check(all(c(sc$p, sc$p_d1, sc$p_d23) >= 0 & c(sc$p, sc$p_d1, sc$p_d23) <= 1), "every chance is between 0 and 1")
check(max(abs(sc$p - (w * sc$p_d1 + (1 - w) * sc$p_d23))) < 2e-6, "main chance = training-share blend of the two responses")
check(w > 0.4 && w < 0.7, "share of one-lap responses is plausible")

# Chances only where the model applies: before the stop, 0 < gap <= 6 s.
sc <- sc[B, on = "battle_id", nomatch = 0]
check(all(sc$lap <= sc$ref_lap & sc$gap > 0 & sc$gap <= 6), "no chance after the decision lap or outside the 0-6 s gap range")
last <- L[, .(last = max(lap)), by = battle_id][B, on = "battle_id"]
check(all(last$last <= last$comparison_lap + 3), "replay stops at the 3-lap horizon")
check(all(!is.na(ref$p)), "every battle has a chance at its decision lap")
check(all(L[B, on = "battle_id"][, decision == (lap <= ref_lap)]), "inputs stored for the decision laps only")

# The Reveal file: one row per battle, ids only matched (no rate is computed here).
res_ids <- fread(file.path(PITWALL_DATA_DIR, "results_2025.csv"), select = "battle_id", colClasses = "character")$battle_id
check(setequal(res_ids, ids) && !anyDuplicated(res_ids), "results_2025.csv has one row per battle")

# Support table behind the "read this chance as rough" note (issue #76).
sup <- support_table(pairs)
check(sup$pairs == nrow(pairs[in_core == 1 & year <= 2024]) && sup$max_cars_near_gap[sup$gap_grid == 0.5] == 1,
      "support table built from the 2018-2024 fitting pairs; at most 1 car between near a 0.5 s gap")
lv <- L[battle_id == "2025_22:hamilton:29:hulkenberg:30" & lap == 28]
tn <- trust_note(lv, sup)
check(abs(lv$p - 0.82) < 0.005 && identical(tn$level, "rough") && grepl("track temperature", tn$text),
      "featured Las Vegas lap 28: 82%, rough note for the cold track")

cat(sprintf("\n%d checks passed\n", passed))
