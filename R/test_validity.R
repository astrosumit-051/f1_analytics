# Audit regression checks that need no model fitting or held-out outcomes.
source("R/verify.R")
n <- 0L
check <- function(label, value) {
  stopifnot(isTRUE(value)); n <<- n + 1L; cat("PASS:", label, "\n")
}
a <- tempfile(fileext = ".csv"); b <- tempfile(fileext = ".csv")
writeLines(c("battle_id,event_id,year,split,success_h3", "train,2018_01,2018,train,1",
             "protected,2025_01,2025,test,DO_NOT_CONVERT"), a)
p <- read_pairs(a)
check("protected sentinel is blanked", is.na(p$success_h3[2]))
writeLines(c("battle_id,event_id,year,split,success_h3", "bad,2025_01,2025,train,1"), a)
check("mislabelling a protected year as training fails", inherits(try(read_pairs(a), silent = TRUE), "try-error"))
writeLines(c("id,value", "a,1"), a); writeLines(c("id,other", "a,1"), b)
check("missing comparison column fails", inherits(try(compare_tables(a, b, "id", quiet = TRUE), silent = TRUE), "try-error"))
writeLines(c("id,value", "a,2"), b)
check("numeric drift fails comparison", !compare_tables(a, b, "id", quiet = TRUE)$identical)
writeLines(c("id,value", "a,1", "b,1"), b)
check("extra rows fail comparison", !compare_tables(a, b, "id", quiet = TRUE)$identical)
unlink(c(a, b))
cat(sprintf("ALL %d VALIDITY CHECKS PASSED\n", n))
