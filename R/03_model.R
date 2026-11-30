# 03_model.R: the window models and how they are fitted.
#
# R translation of models/core.py (issue #11). Two kinds of model:
#   * the gap-only baseline: a natural cubic spline in the starting gap (3 degrees
#     of freedom) in a plain logistic regression;
#   * random-intercept logistic regressions (primary_v1, the 2024 candidates and
#     final_v1): the same spline, a shift and a gap slope for two-to-three-lap
#     delays, standardised decision-time features, and a normal intercept for each
#     race.
#
# The random-intercept models are fitted by maximum likelihood, integrating over the
# race intercept with 25-node Gauss-Hermite quadrature, exactly as the Python does.
# Predictions are for a new race: p = E_z[ logistic(x'b + sigma z) ], z ~ N(0, 1).
# Everything a model learns from data (spline knots, centring and scaling, the value
# used for a missing feature) is learnt from the rows it is fitted on, so the race
# bootstrap can refit it on any resample. 04_window.R cross-checks the final model
# against lme4::glmer, which uses adaptive quadrature.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

# ---------------------------------------------------------------- quadrature

#' Nodes and weights for E[f(z)], z ~ N(0, 1), by the Golub-Welsch method for the
#' probabilists' Hermite polynomials (numpy's hermegauss). Weights sum to one.
gauss_hermite <- function(n) {
  jacobi <- matrix(0, n, n)
  off <- sqrt(seq_len(n - 1))
  jacobi[cbind(1:(n - 1), 2:n)] <- off
  jacobi[cbind(2:n, 1:(n - 1))] <- off
  e <- eigen(jacobi, symmetric = TRUE)
  ord <- order(e$values)
  w <- e$vectors[1, ord]^2
  list(z = e$values[ord], w = w / sum(w))
}
GH <- gauss_hermite(25)

# ---------------------------------------------------------------- spline

#' df + 1 knots at evenly spaced quantiles of x (the ends are the minimum and maximum).
natural_spline_knots <- function(x, df = 3) unname(quantile(x, seq(0, 1, length.out = df + 1), type = 7))

#' Natural cubic spline basis without intercept (Hastie, Tibshirani and Friedman,
#' eq. 5.4-5.5): x, then K - 2 curved terms; linear beyond the end knots.
natural_spline_basis <- function(x, knots) {
  K <- length(knots)
  d <- function(j) (pmax(x - knots[j], 0)^3 - pmax(x - knots[K], 0)^3) / (knots[K] - knots[j])
  cols <- list(x)
  for (j in seq_len(K - 2)) cols[[j + 1]] <- d(j) - d(K - 1)
  do.call(cbind, cols)
}

# ---------------------------------------------------------------- model specifications

PRIMARY_FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars",
                      "cars_between_at_ref", "overtaking_difficulty")

spec <- function(id, numeric = character(0), delay_terms = FALSE, era = FALSE, random_intercept = FALSE) {
  list(model_id = id, numeric = numeric, delay_terms = delay_terms, era = era,
       random_intercept = random_intercept, spline_df = 3)
}

SPECS <- list(
  baseline_gap_v1 = spec("baseline_gap_v1"),
  primary_v1 = spec("primary_v1", PRIMARY_FEATURES, delay_terms = TRUE, random_intercept = TRUE),
  # 2024 candidates (issue #14): one extra term each on top of primary_v1.
  primary_era_v1 = spec("primary_era_v1", PRIMARY_FEATURES, TRUE, era = TRUE, random_intercept = TRUE),
  primary_pace_v1 = spec("primary_pace_v1", c(PRIMARY_FEATURES, "recent_pace_diff_sec"), TRUE, random_intercept = TRUE),
  primary_temp_v1 = spec("primary_temp_v1", c(PRIMARY_FEATURES, "track_temp_c"), TRUE, random_intercept = TRUE),
  # The model chosen on 2024 by the pre-written rule (DECISIONS D-010).
  final_v1 = spec("final_v1", c(PRIMARY_FEATURES, "recent_pace_diff_sec", "track_temp_c"), TRUE,
                  random_intercept = TRUE)
)

# ---------------------------------------------------------------- design matrix

#' Learn the design (knots, centring, scaling, imputation values) from fitting rows.
learn_design <- function(sp, rows) {
  gap <- as.numeric(rows$gap_before_sec)
  d <- list(spec = sp, knots = natural_spline_knots(gap, sp$spline_df), centre = list(),
            scale = list(), impute = list())
  for (col in sp$numeric) {
    v <- suppressWarnings(as.numeric(rows[[col]]))
    d$impute[[col]] <- median(v, na.rm = TRUE)        # a missing value takes the median
    v[is.na(v)] <- d$impute[[col]]
    d$centre[[col]] <- mean(v)
    s <- sd(v)
    d$scale[[col]] <- if (is.na(s) || s == 0) 1 else s
  }
  d$centre$gap <- mean(gap)
  d$names <- c("intercept", paste0("gap_ns", seq_len(sp$spline_df)),
               if (sp$delay_terms) c("d23", "d23_x_gap"),
               if (sp$era) "post2022",
               if (length(sp$numeric)) paste0(sp$numeric, "_z"))
  d
}

#' Design matrix for any rows, using a learnt design.
design_matrix <- function(d, rows) {
  sp <- d$spec
  gap <- as.numeric(rows$gap_before_sec)
  basis <- natural_spline_basis(gap, d$knots)
  # Fixed rescaling so the optimiser sees columns of similar size (as in the Python).
  basis <- sweep(basis, 2, c(3, rep(10, ncol(basis) - 1)), "/")
  X <- cbind(1, basis)
  if (sp$delay_terms) {
    d23 <- as.numeric(rows$delay_group == "d23")
    X <- cbind(X, d23, d23 * (gap - d$centre$gap))
  }
  if (sp$era) X <- cbind(X, as.numeric(rows$era == "post2022"))
  for (col in sp$numeric) {
    v <- suppressWarnings(as.numeric(rows[[col]]))
    v[is.na(v)] <- d$impute[[col]]
    X <- cbind(X, (v - d$centre[[col]]) / d$scale[[col]])
  }
  dimnames(X) <- list(NULL, d$names)
  X
}

# ---------------------------------------------------------------- likelihoods

#' Negative log-likelihood and gradient of a plain logistic regression.
negll_glm <- function(beta, X, y) {
  eta <- drop(X %*% beta)
  ll <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
  list(value = -sum(ll), gradient = -drop(crossprod(X, y - plogis(eta))))
}

#' Negative log-likelihood and gradient of the random-intercept logistic regression,
#' integrating each race's intercept out with Gauss-Hermite quadrature.
#' theta = (beta, log sigma); `groups` are race indices 1..G.
negll_glmm <- function(theta, X, y, groups, n_groups) {
  k <- length(theta)
  beta <- theta[-k]; sigma <- exp(theta[k])
  eta <- outer(drop(X %*% beta), sigma * GH$z, "+")                  # pairs x nodes
  ll_i <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
  ll_g <- rowsum(ll_i, groups, reorder = TRUE)                       # races x nodes
  a <- sweep(ll_g, 2, log(GH$w), "+")
  m <- apply(a, 1, max)
  lse <- m + log(rowSums(exp(a - m)))                                # log-likelihood per race
  post <- exp(a - lse)                                               # posterior weight of each node
  resid <- y - plogis(eta)
  w_i <- post[groups, , drop = FALSE]
  g_beta <- crossprod(X, rowSums(w_i * resid))
  g_ls <- sum(w_i * resid * rep(GH$z, each = nrow(resid))) * sigma
  list(value = -sum(lse), gradient = -c(drop(g_beta), g_ls))
}

numeric_hessian <- function(f, x, eps = 1e-5) {
  k <- length(x)
  H <- matrix(0, k, k)
  for (i in seq_len(k)) {
    e <- rep(0, k); e[i] <- eps
    H[, i] <- (f(x + e)$gradient - f(x - e)$gradient) / (2 * eps)
  }
  (H + t(H)) / 2
}

# ---------------------------------------------------------------- fitting

#' Fit a model to the rows with a known outcome. Returns the estimates, their
#' covariance, the log-likelihood and the learnt design.
fit_model <- function(sp, rows, outcome) {
  known <- !is.na(rows[[outcome]])
  rows <- rows[known]
  y <- as.numeric(rows[[outcome]])
  if (length(unique(y)) < 2) stop("Need both outcome classes to fit.")
  d <- learn_design(sp, rows)
  X <- design_matrix(d, rows)
  if (sp$random_intercept) {
    groups <- match(rows$event_id, unique(rows$event_id))
    f <- function(t) negll_glmm(t, X, y, groups, max(groups))
    start <- c(rep(0, ncol(X)), log(0.5))
  } else {
    f <- function(t) negll_glm(t, X, y)
    start <- rep(0, ncol(X))
  }
  opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "BFGS",
               control = list(maxit = 5000, reltol = 1e-14))
  theta <- opt$par
  # Polish with Newton steps so the optimum does not depend on the optimiser's tolerance.
  for (i in 1:20) {
    g <- f(theta)$gradient
    if (max(abs(g)) < 1e-9) break
    step <- tryCatch(solve(numeric_hessian(f, theta), g), error = function(e) NULL)
    if (is.null(step) || !all(is.finite(step))) break
    if (f(theta - step)$value > f(theta)$value + 1e-10) break
    theta <- theta - step
  }
  converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 1e-3
  if (sp$random_intercept && !converged) {
    # On an odd bootstrap resample the race SD can run off to infinity; retry with it
    # bounded to [0.00005, 20], which leaves interior optima unchanged (as in Python).
    lower <- c(rep(-Inf, ncol(X)), log(5e-5)); upper <- c(rep(Inf, ncol(X)), log(20))
    opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "L-BFGS-B",
                 lower = lower, upper = upper, control = list(maxit = 5000, factr = 10))
    theta <- opt$par
    converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 1e-3
  }
  cov <- tryCatch(solve(numeric_hessian(f, theta)), error = function(e) NULL)
  k <- ncol(X)
  sigma <- if (sp$random_intercept) exp(theta[k + 1]) else 0
  if (sigma < 1e-4) sigma <- 0
  list(spec = sp, design = d, beta = setNames(theta[1:k], d$names), sigma = sigma, cov = cov,
       loglik = -f(theta)$value, n = nrow(rows), races = length(unique(rows$event_id)),
       converged = converged)
}

#' Probability of success for a new race (the race intercept integrated out).
predict_model <- function(m, rows) {
  eta <- drop(design_matrix(m$design, rows) %*% m$beta)
  if (m$sigma <= 0) return(plogis(eta))
  drop(plogis(outer(eta, m$sigma * GH$z, "+")) %*% GH$w)
}

#' Coefficient table: estimate and standard error per term, plus the race SD.
model_coefficients <- function(m) {
  k <- length(m$beta)
  se <- if (is.null(m$cov)) rep(NA_real_, k) else sqrt(diag(m$cov))[1:k]
  out <- data.table(term = names(m$beta), estimate = unname(m$beta), std_error = se)
  if (m$spec$random_intercept) out <- rbind(out, data.table(term = "race_sd", estimate = m$sigma, std_error = NA_real_))
  out
}
