# From the submission folder, pass the path to the audited pair_diagnostics.csv.
source("model.R")
args <- commandArgs(TRUE)
if (length(args) != 1L) stop("Pass the audited pair_diagnostics.csv path.")
pairs <- fread("data/pairs_train.csv")
audit <- fread(args[1L], select = c(names(pairs), "ref_lap", "chaser_stop_lap", "chaser_position"))
positions <- audit[, .(battle_id, chaser_position_at_ref = chaser_position)]
aligned <- align_positions(pairs, positions)
matched <- audit[match(pairs$battle_id, audit$battle_id)]
stopifnot(identical(matched$battle_id, pairs$battle_id),
          isTRUE(all.equal(as.data.frame(pairs), as.data.frame(matched[, names(pairs), with = FALSE]), tolerance = 0)),
          all(matched$ref_lap == matched$chaser_stop_lap - 1L), nrow(pairs) == 564L)
fwrite(data.table(battle_id = pairs$battle_id, chaser_position_at_ref = aligned),
       "data/chaser_position_at_ref.csv", eol = "\n")
cat("Exported one audited reference-lap position for each of the 564 training matchups.\n")
