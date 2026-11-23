# ==============================================================================
# 03_tests.R: who intends to leave for another job? Survey-weighted descriptives
# and bivariate tests, each with an effect size (with 557,000 respondents almost
# every p-value is tiny, so effect sizes are what matter).
#
#   Categorical vs outcome : Rao-Scott chi-square (design-based) + Cramer's V
#   Continuous  vs outcome : design-based t-test + weighted Cohen's d
#                            design-based Wilcoxon rank test (Mann-Whitney) on a
#                            50,000-person random subsample + weighted rank-biserial r
#   All p-values Holm-adjusted for multiple testing.
#
# FEVS has no salary variable; satisfaction with pay (Q71) stands in for income.
# ==============================================================================
suppressPackageStartupMessages({ library(data.table); library(survey) })
options(survey.lonely.psu = "adjust")
set.seed(2024)

d <- fread("data/fevs2024_analysis.csv.gz", stringsAsFactors = TRUE)
d <- d[!is.na(leave_for_job)]
des <- svydesign(ids = ~1, strata = ~agency, weights = ~weight, data = d)

# ---- 1. Overall intent to leave, by reason (all respondents who answered) -------
all <- fread("data/fevs2024_analysis.csv.gz")[!is.na(leaving_reason) & leaving_reason != ""]
reasons <- all[, .(respondents = .N, weighted_pct = 100 * sum(weight)), by = leaving_reason]
reasons[, weighted_pct := round(weighted_pct / sum(weighted_pct) * 100, 1)]
fwrite(reasons[order(-weighted_pct)], "output/tables/leaving_reasons.csv")

# ---- 2. Categorical characteristics ----------------------------------------------
cats <- c("supervisor_status", "age_group", "tenure", "sex", "telework",
          "military", "disability", "race", "hispanic")
cat_rates <- rbindlist(lapply(cats, function(v) {
  f <- as.formula(paste0("~leave_for_job"))
  r <- svyby(f, as.formula(paste0("~", v)), des, svymean, na.rm = TRUE)
  data.table(variable = v, group = as.character(r[[v]]),
             respondents = as.integer(table(d[[v]])[as.character(r[[v]])]),
             leave_pct = 100 * r$leave_for_job, se_pct = 100 * SE(r))
}))
fwrite(cat_rates, "output/tables/leave_rate_by_group.csv")

cramers_v <- function(v) {
  tab <- svytable(as.formula(paste0("~", v, "+leave_for_job")), des)
  tab <- tab / sum(tab) * nrow(d)                 # rescale weighted table to sample size
  chi <- suppressWarnings(chisq.test(tab, correct = FALSE)$statistic)
  as.numeric(sqrt(chi / (sum(tab) * (min(dim(tab)) - 1))))
}
cat_tests <- rbindlist(lapply(cats, function(v) {
  t <- svychisq(as.formula(paste0("~", v, "+leave_for_job")), des, statistic = "F")
  data.table(variable = v, test = "Rao-Scott chi-square (F)", statistic = unname(t$statistic),
             p_value = t$p.value, effect_size = cramers_v(v), effect_measure = "Cramer's V")
}))

# ---- 3. Continuous workplace measures ---------------------------------------------
conts <- c("supervisor", "senior_leaders", "intrinsic_work", "pay_satisfaction", "recognition",
           "involvement", "workload_ok", "skill_development", "job_satisfaction")
wmean <- function(x, w) sum(x * w) / sum(w)
wsd   <- function(x, w) sqrt(sum(w * (x - wmean(x, w))^2) / sum(w))
# weighted P(X_stay > X_leave) + 0.5 P(tie) via weighted ranks -> rank-biserial r
rank_biserial <- function(x, g, w) {
  o <- order(x); x <- x[o]; g <- g[o]; w <- w[o]
  w1 <- w * (g == 1); w0 <- w * (g == 0)
  u <- unique(x)
  c1 <- tapply(w1, factor(x, levels = u), sum); c0 <- tapply(w0, factor(x, levels = u), sum)
  below0 <- cumsum(c0) - c0
  p_leave_gt <- sum(c1 * (below0 + 0.5 * c0)) / (sum(c1) * sum(c0))
  2 * p_leave_gt - 1          # negative = leavers score lower
}
sub_idx <- sample(nrow(d), 50000)
des_sub <- svydesign(ids = ~1, strata = ~agency, weights = ~weight, data = d[sub_idx])

cont_rows <- rbindlist(lapply(conts, function(v) {
  ok <- !is.na(d[[v]])
  x <- d[[v]][ok]; g <- d$leave_for_job[ok]; w <- d$weight[ok]
  m1 <- wmean(x[g == 1], w[g == 1]); m0 <- wmean(x[g == 0], w[g == 0])
  sp <- sqrt((wsd(x[g == 1], w[g == 1])^2 + wsd(x[g == 0], w[g == 0])^2) / 2)
  tt <- svyttest(as.formula(paste0(v, "~leave_for_job")), subset(des, !is.na(get(v))))
  rk <- svyranktest(as.formula(paste0(v, "~leave_for_job")), subset(des_sub, !is.na(get(v))))
  rbind(
    data.table(variable = v, test = "Design-based t-test", statistic = unname(tt$statistic),
               p_value = tt$p.value, effect_size = (m1 - m0) / sp, effect_measure = "Cohen's d (leave - stay)",
               mean_stay = m0, mean_leave = m1),
    data.table(variable = v, test = "Design-based Wilcoxon / Mann-Whitney (n = 50,000)",
               statistic = unname(rk$statistic), p_value = rk$p.value,
               effect_size = rank_biserial(x, g, w), effect_measure = "Rank-biserial r (leave vs stay)",
               mean_stay = m0, mean_leave = m1))
}))

tests <- rbind(cat_tests, cont_rows, fill = TRUE)
tests[, p_holm := p.adjust(p_value, method = "holm")]
fwrite(tests, "output/tables/bivariate_tests.csv")

overall <- svymean(~leave_for_job, des)
cat(sprintf("Weighted share intending to leave for another job: %.1f%% (SE %.2f)\n",
            100 * coef(overall), 100 * SE(overall)))
print(reasons)
print(tests[, .(variable, test = substr(test, 1, 30), effect_measure,
                effect_size = round(effect_size, 3), p_holm = signif(p_holm, 2))])
