# Numerical engine copied from the audited R analysis; no fitting or file writes on source.
suppressPackageStartupMessages(library(data.table))
gauss_hermite <- function(n) {
    jacobi <- matrix(0, n, n)
    off <- sqrt(seq_len(n - 1))
    jacobi[cbind(1:(n - 1), 2:n)] <- off
    jacobi[cbind(2:n, 1:(n - 1))] <- off
    e <- eigen(jacobi, symmetric = TRUE)
    ord <- order(e$values)
    w <- e$vectors[1, ord]^2
    list(z = e$values[ord], w = w/sum(w))
}

GH <- gauss_hermite(25)

natural_spline_knots <- function(x, df = 3) unname(quantile(x, seq(0, 1, length.out = df + 1), type = 7))

natural_spline_basis <- function(x, knots) {
    K <- length(knots)
    d <- function(j) (pmax(x - knots[j], 0)^3 - pmax(x - knots[K], 0)^3)/(knots[K] - knots[j])
    cols <- list(x)
    for (j in seq_len(K - 2)) cols[[j + 1]] <- d(j) - d(K - 1)
    do.call(cbind, cols)
}

PRIMARY_FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref", 
    "overtaking_difficulty")

spec <- function(id, numeric = character(0), delay_terms = FALSE, era = FALSE, random_intercept = FALSE) {
    list(model_id = id, numeric = numeric, delay_terms = delay_terms, era = era, random_intercept = random_intercept, 
        spline_df = 3)
}

learn_design <- function(sp, rows) {
    gap <- as.numeric(rows$gap_before_sec)
    d <- list(spec = sp, knots = natural_spline_knots(gap, sp$spline_df), centre = list(), scale = list(), 
        impute = list())
    for (col in sp$numeric) {
        v <- suppressWarnings(as.numeric(rows[[col]]))
        d$impute[[col]] <- median(v, na.rm = TRUE)
        v[is.na(v)] <- d$impute[[col]]
        d$centre[[col]] <- mean(v)
        s <- sd(v)
        d$scale[[col]] <- if (is.na(s) || s == 0) 
            1
        else s
    }
    d$centre$gap <- mean(gap)
    d$names <- c("intercept", paste0("gap_ns", seq_len(sp$spline_df)), if (sp$delay_terms) c("d23", "d23_x_gap"), 
        if (sp$era) "post2022", if (length(sp$numeric)) paste0(sp$numeric, "_z"))
    d
}

design_matrix <- function(d, rows) {
    sp <- d$spec
    gap <- as.numeric(rows$gap_before_sec)
    basis <- natural_spline_basis(gap, d$knots)
    basis <- sweep(basis, 2, c(3, rep(10, ncol(basis) - 1)), "/")
    X <- cbind(1, basis)
    if (sp$delay_terms) {
        d23 <- as.numeric(rows$delay_group == "d23")
        X <- cbind(X, d23, d23 * (gap - d$centre$gap))
    }
    if (sp$era) 
        X <- cbind(X, as.numeric(rows$era == "post2022"))
    for (col in sp$numeric) {
        v <- suppressWarnings(as.numeric(rows[[col]]))
        v[is.na(v)] <- d$impute[[col]]
        X <- cbind(X, (v - d$centre[[col]])/d$scale[[col]])
    }
    dimnames(X) <- list(NULL, d$names)
    X
}

negll_glm <- function(beta, X, y) {
    eta <- drop(X %*% beta)
    ll <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
    list(value = -sum(ll), gradient = -drop(crossprod(X, y - plogis(eta))))
}

negll_glmm <- function(theta, X, y, groups, n_groups) {
    k <- length(theta)
    beta <- theta[-k]
    sigma <- exp(theta[k])
    eta <- outer(drop(X %*% beta), sigma * GH$z, "+")
    ll_i <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
    ll_g <- rowsum(ll_i, groups, reorder = TRUE)
    a <- sweep(ll_g, 2, log(GH$w), "+")
    m <- apply(a, 1, max)
    lse <- m + log(rowSums(exp(a - m)))
    post <- exp(a - lse)
    resid <- y - plogis(eta)
    w_i <- post[groups, , drop = FALSE]
    g_beta <- crossprod(X, rowSums(w_i * resid))
    g_ls <- sum(w_i * resid * rep(GH$z, each = nrow(resid))) * sigma
    list(value = -sum(lse), gradient = -c(drop(g_beta), g_ls))
}

numeric_hessian <- function(f, x, eps = 1e-05) {
    k <- length(x)
    H <- matrix(0, k, k)
    for (i in seq_len(k)) {
        e <- rep(0, k)
        e[i] <- eps
        H[, i] <- (f(x + e)$gradient - f(x - e)$gradient)/(2 * eps)
    }
    (H + t(H))/2
}

fit_model <- function(sp, rows, outcome) {
    known <- !is.na(rows[[outcome]])
    rows <- rows[known]
    y <- as.numeric(rows[[outcome]])
    if (length(unique(y)) < 2) 
        stop("Need both outcome classes to fit.")
    d <- learn_design(sp, rows)
    X <- design_matrix(d, rows)
    if (sp$random_intercept) {
        groups <- match(rows$event_id, unique(rows$event_id))
        f <- function(t) negll_glmm(t, X, y, groups, max(groups))
        start <- c(rep(0, ncol(X)), log(0.5))
    }
    else {
        f <- function(t) negll_glm(t, X, y)
        start <- rep(0, ncol(X))
    }
    opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "BFGS", control = list(maxit = 5000, 
        reltol = 1e-14))
    theta <- opt$par
    for (i in 1:20) {
        g <- f(theta)$gradient
        if (max(abs(g)) < 1e-09) 
            break
        step <- tryCatch(solve(numeric_hessian(f, theta), g), error = function(e) NULL)
        if (is.null(step) || !all(is.finite(step))) 
            break
        if (f(theta - step)$value > f(theta)$value + 1e-10) 
            break
        theta <- theta - step
    }
    converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 0.001
    if (sp$random_intercept && !converged) {
        lower <- c(rep(-Inf, ncol(X)), log(5e-05))
        upper <- c(rep(Inf, ncol(X)), log(20))
        opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "L-BFGS-B", lower = lower, 
            upper = upper, control = list(maxit = 5000, factr = 10))
        theta <- opt$par
        converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 0.001
    }
    cov <- tryCatch(solve(numeric_hessian(f, theta)), error = function(e) NULL)
    k <- ncol(X)
    sigma <- if (sp$random_intercept) 
        exp(theta[k + 1])
    else 0
    if (sigma < 1e-04) 
        sigma <- 0
    list(spec = sp, design = d, beta = setNames(theta[1:k], d$names), sigma = sigma, cov = cov, loglik = -f(theta)$value, 
        n = nrow(rows), races = length(unique(rows$event_id)), converged = converged)
}

predict_model <- function(m, rows) {
    eta <- drop(design_matrix(m$design, rows) %*% m$beta)
    if (m$sigma <= 0) 
        return(plogis(eta))
    drop(plogis(outer(eta, m$sigma * GH$z, "+")) %*% GH$w)
}

SPECS <-
list(final_v1 = list(model_id = "final_v1", numeric = c("tyre_age_diff", 
"circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref", 
"overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c"
), delay_terms = TRUE, era = FALSE, random_intercept = TRUE, 
    spline_df = 3), primary_v1 = list(model_id = "primary_v1", 
    numeric = c("tyre_age_diff", "circuit_pitlane_median_sec", 
    "rejoin_traffic_cars", "cars_between_at_ref", "overtaking_difficulty"
    ), delay_terms = TRUE, era = FALSE, random_intercept = TRUE, 
    spline_df = 3), baseline_gap_v1 = list(model_id = "baseline_gap_v1", 
    numeric = character(0), delay_terms = FALSE, era = FALSE, 
    random_intercept = FALSE, spline_df = 3))

GAPS <- round((1:60)/10, 1)

FEATURE_MEDIANS <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref", 
    "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c", "chaser_tyre_age", "leader_tyre_age", 
    "overtaking_imputed")

training_core <- function(pairs = read_pairs()) pairs[in_core == 1 & split == "train"]

grid_profile <- function(rows, gaps, group) {
    prof <- data.table(gap_before_sec = gaps, delay_group = group)
    for (col in FEATURE_MEDIANS) prof[[col]] <- median(as.numeric(rows[[col]]), na.rm = TRUE)
    era_counts <- table(rows$era)
    prof$era <- names(era_counts)[which.max(era_counts)]
    prof
}

crossing_status <- function(gaps, p, threshold) {
    if (length(gaps) < 2) 
        return(list(x = NA_real_, status = "insufficient_grid"))
    if (all(p == threshold)) 
        return(list(x = NA_real_, status = "flat_at_threshold"))
    hits <- c()
    for (i in seq_len(length(gaps) - 1)) {
        left <- p[i]
        right <- p[i + 1]
        if (left >= threshold && threshold > right) 
            hits <- c(hits, gaps[i] + (left - threshold)/(left - right) * (gaps[i + 1] - gaps[i]))
    }
    n <- length(p)
    if (p[n] == threshold && p[n - 1] > threshold) 
        hits <- c(hits, gaps[n])
    if (length(hits) == 1) 
        return(list(x = hits, status = "crossed"))
    list(x = NA_real_, status = if (length(hits)) "multiple_downward_crossings" else "no_downward_crossing")
}

crossing <- function(gaps, p, threshold) crossing_status(gaps, p, threshold)$x

