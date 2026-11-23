# ==============================================================================
# 04_logistic.R: survey-weighted binary logistic regression of intent to leave
# for another job, with odds ratios, 95% CIs and multicollinearity checks (VIF).
#
# Workplace measures are on the 1-5 FEVS scale, so each OR is the change in the
# odds of intending to leave per 1-point (one answer category) higher rating.
# Job satisfaction (Q70) is deliberately NOT a predictor: it is close to the
# outcome itself and would absorb the effects of the actionable drivers.
# Agency enters as a fixed effect so comparisons are within agency.
# ==============================================================================
suppressPackageStartupMessages({ library(data.table); library(survey); library(car) })
options(survey.lonely.psu = "adjust")

d <- fread("data/fevs2024_analysis.csv.gz", stringsAsFactors = TRUE)
drivers <- c("supervisor", "senior_leaders", "intrinsic_work", "pay_satisfaction",
             "recognition", "involvement", "workload_ok", "skill_development")
demog <- c("telework", "supervisor_status", "age_group", "tenure", "sex", "military", "disability")
d <- d[!is.na(leave_for_job) & complete.cases(d[, ..drivers])]
for (v in drivers) set(d, j = v, value = as.numeric(d[[v]]))   # 1-5 scores as doubles
d[, telework := relevel(factor(telework), ref = "On-site (no telework)")]
d[, supervisor_status := relevel(factor(supervisor_status), ref = "Non-supervisor")]
d[, age_group := relevel(factor(age_group), ref = "40 or older")]
d[, tenure := relevel(factor(tenure), ref = "10 years or fewer")]
d[, sex := relevel(factor(sex), ref = "Male")]
d[, military := relevel(factor(military), ref = "No military service")]
d[, disability := relevel(factor(disability), ref = "No")]
cat("Model sample:", nrow(d), "respondents\n")

des <- svydesign(ids = ~1, strata = ~agency, weights = ~weight, data = d)
form <- as.formula(paste("leave_for_job ~", paste(c(drivers, demog, "agency"), collapse = " + ")))
fit <- svyglm(form, design = des, family = quasibinomial())

ci <- confint(fit)
or <- data.table(term = names(coef(fit)), estimate = coef(fit),
                 odds_ratio = exp(coef(fit)), ci_low = exp(ci[, 1]), ci_high = exp(ci[, 2]),
                 p_value = summary(fit)$coefficients[, 4])
or <- or[!grepl("^agency|Intercept", term)]
fwrite(or, "output/tables/logistic_odds_ratios.csv")

# ---- Multicollinearity: (G)VIF from the same model fitted with weights ---------------
gfit <- glm(form, data = d, weights = weight / mean(weight), family = quasibinomial())
v <- car::vif(gfit)
vif_tab <- data.table(term = rownames(v), GVIF = v[, "GVIF"], df = v[, "Df"],
                      GVIF_adj = v[, "GVIF^(1/(2*Df))"])
vif_tab[, comparable_VIF := GVIF_adj^2]   # squared adjusted GVIF is on the usual VIF scale
fwrite(vif_tab, "output/tables/vif.csv")

# ---- Practical scenario (associational, not causal) --------------------------------
# What would the weighted intent-to-leave rate be if everyone rating their
# supervisor below "agree" (mean < 4) instead had the average rating of those
# rating at least 4, all else unchanged? Same for recognition and senior leaders.
base <- weighted.mean(predict(fit, newdata = d, type = "response"), d$weight)
scen <- function(var) {
  nd <- copy(d)
  hi <- weighted.mean(d[get(var) >= 4, get(var)], d[get(var) >= 4, weight])
  nd[get(var) < 4, (var) := hi]
  p <- weighted.mean(predict(fit, newdata = nd, type = "response"), nd$weight)
  data.table(driver = var, share_below_favorable = weighted.mean(d[[var]] < 4, d$weight),
             baseline_pct = 100 * base, scenario_pct = 100 * p,
             reduction_pts = 100 * (base - p),
             employees_represented = (base - p) * sum(d$weight))
}
scen_tab <- rbindlist(lapply(c("supervisor", "senior_leaders", "recognition",
                               "pay_satisfaction", "intrinsic_work", "workload_ok"), scen))
fwrite(scen_tab, "output/tables/scenarios.csv")

print(or[, .(term, OR = round(odds_ratio, 3), ci_low = round(ci_low, 3), ci_high = round(ci_high, 3))])
print(vif_tab[, .(term, comparable_VIF = round(comparable_VIF, 2))])
print(scen_tab[, lapply(.SD, function(x) if (is.numeric(x)) round(x, 2) else x)])
