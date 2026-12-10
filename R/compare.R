# compare.R: check an R output table against the committed Python one, cell by cell.
#
# Prints, per column, how many cells disagree. It never prints a cell value, so it
# is safe to use on tables that hold held-out outcome columns: a count of
# disagreements between two copies of a table says nothing about the outcomes.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

#' Compare two CSV files row by row on `key` (one or more columns).
#'
#' Numbers agree when they differ by at most `tol`; text must match exactly; NA
#' matches only NA. Returns a data.table with one row per column: the number of
#' rows compared and the number that disagree. `columns` limits the check.
#' With `blank_heldout = TRUE` the outcome columns of 2024-2026 rows are blanked in
#' both tables first, so the check never touches a held-out outcome. `py_rows`, a
#' function of the Python table, keeps only the rows it returns TRUE for (used where
#' the R table covers the training seasons only).
compare_tables <- function(r_path, py_path, key, columns = NULL, tol = 1e-6, label = basename(r_path),
                           blank_heldout = FALSE, quiet = FALSE, py_rows = NULL) {
  a <- fread(r_path, colClasses = "character", na.strings = c("NA", ""), encoding = "UTF-8")
  b <- fread(py_path, colClasses = "character", na.strings = c("NA", ""), encoding = "UTF-8")
  if (!is.null(py_rows)) b <- b[py_rows(b)]
  required <- unique(c(key, if (is.null(columns)) union(names(a), names(b)) else columns))
  absent <- union(setdiff(required, names(a)), setdiff(required, names(b)))
  if (length(absent)) stop("Missing comparison columns: ", paste(absent, collapse = ", "))
  if (blank_heldout) for (tab in list(a, b)) for (col in intersect(OUTCOME_COLS, names(tab)))
    set(tab, which(tab$split != "train"), col, NA_character_)
  # Write-out differences that are not differences: "1" vs "1.0" in a key, TRUE vs True.
  canon <- function(x) {
    n <- suppressWarnings(as.numeric(x))
    if (all(is.na(n) == is.na(x))) return(as.character(n))
    if (all(toupper(x[!is.na(x)]) %in% c("TRUE", "FALSE"))) return(toupper(x))
    x
  }
  for (tab in list(a, b)) for (col in names(tab)) {
    v <- tab[[col]]; v[!is.na(v) & v == ""] <- NA   # an empty text cell is a missing value
    set(tab, j = col, value = canon(v))
  }
  if (anyDuplicated(a, by = key) || anyDuplicated(b, by = key)) stop("key ", paste(key, collapse = "+"), " is not unique")
  cols <- setdiff(intersect(names(b), names(a)), key)
  if (!is.null(columns)) cols <- intersect(cols, columns)
  only_r <- fsetdiff(a[, ..key], b[, ..key])
  only_py <- fsetdiff(b[, ..key], a[, ..key])
  m <- merge(a, b, by = key, suffixes = c(".r", ".py"))
  res <- rbindlist(lapply(cols, function(col) {
    x <- m[[paste0(col, ".r")]]; y <- m[[paste0(col, ".py")]]
    xn <- suppressWarnings(as.numeric(x)); yn <- suppressWarnings(as.numeric(y))
    numeric_col <- all(is.na(x) == is.na(xn)) && all(is.na(y) == is.na(yn))
    same <- if (numeric_col) (is.na(xn) & is.na(yn)) | (!is.na(xn) & !is.na(yn) & abs(xn - yn) <= tol)
            else (is.na(x) & is.na(y)) | (!is.na(x) & !is.na(y) & x == y)
    gap <- if (numeric_col && any(!is.na(xn) & !is.na(yn))) max(abs(xn - yn), na.rm = TRUE) else NA_real_
    data.table(column = col, rows = nrow(m), differ = sum(!same), largest_difference = gap)
  }))
  if (!quiet) msg("%s: %d rows in R, %d in Python, %d matched on %s; %d only in R, %d only in Python; %d of %d columns identical",
      label, nrow(a), nrow(b), nrow(m), paste(key, collapse = "+"), nrow(only_r), nrow(only_py),
      sum(res$differ == 0), nrow(res))
  bad <- res[differ > 0]
  if (nrow(bad) && !quiet) print(bad[, .(column, rows, differ)])
  invisible(list(summary = res, only_r = only_r, only_py = only_py,
                 identical = nrow(bad) == 0 && nrow(only_r) == 0 && nrow(only_py) == 0))
}
