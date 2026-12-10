# Always launch this folder's explorer, never another app already on the port.
script <- grep("^--file=", commandArgs(), value=TRUE)
root <- if(length(script)) dirname(sub("^--file=", "", script[1])) else getwd()
setwd(normalizePath(root, mustWork=TRUE))
version <- paste(R.version$major, strsplit(R.version$minor, ".", fixed=TRUE)[[1]][1], sep=".")
.libPaths(c(file.path(Sys.getenv("LOCALAPPDATA"), "R/win-library", version), .libPaths()))
if ("--check" %in% commandArgs(TRUE)) {
 source(file.path("tools", "check_submission.R"))
} else {
 shiny::runApp(getwd(),host="127.0.0.1",port=httpuv::randomPort(),launch.browser=TRUE)
}
