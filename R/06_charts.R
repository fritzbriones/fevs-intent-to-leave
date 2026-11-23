# ==============================================================================
# 06_charts.R: figures for the README (each title states the finding).
# Reads the tables written by scripts 03-05 plus the analysis data.
# ==============================================================================
suppressPackageStartupMessages({ library(data.table); library(ggplot2); library(scales); library(readxl) })

DARK <- "#264653"; ACCENT <- "#e76f51"; GREY <- "#8d99ae"; LIGHT <- "#cfd8dc"
theme_set(theme_minimal(base_size = 11) +
  theme(plot.title = element_text(face = "bold", size = 13), plot.title.position = "plot",
        plot.caption = element_text(colour = "grey45", hjust = 0, size = 8),
        plot.caption.position = "plot", panel.grid.minor = element_blank()))
save <- function(p, f, w = 9, h = 5.2) {
  if (!is.null(p$labels$caption)) p$labels$caption <- stringr::str_wrap(p$labels$caption, round(w * 17))
  ggsave(file.path("output/figures", f), p, width = w, height = h, dpi = 200, bg = "white")
}
src <- "Source: OPM Federal Employee Viewpoint Survey 2024, public release data file (n = 674,207). Survey-weighted."

d <- fread("data/fevs2024_analysis.csv.gz", stringsAsFactors = FALSE)
nice <- c(supervisor = "Supervisor (5-item index)", senior_leaders = "Senior leaders (5-item index)",
          intrinsic_work = "Meaningful work (5-item index)", pay_satisfaction = "Satisfaction with pay",
          recognition = "Satisfaction with recognition", involvement = "Involvement in decisions",
          workload_ok = "Workload is reasonable", skill_development = "Chance to improve skills",
          job_satisfaction = "Job satisfaction")

# ---- 1. Who intends to leave, and why --------------------------------------------------
r <- fread("output/tables/leaving_reasons.csv")
r[, leaving_reason := factor(leaving_reason, levels = rev(c("Not leaving", "Another federal job",
                                                            "Job outside government", "Other reason")))]
p1 <- ggplot(r, aes(weighted_pct, leaving_reason,
                    fill = leaving_reason %in% c("Another federal job", "Job outside government"))) +
  geom_col(width = 0.7) +
  geom_text(aes(label = sprintf("%.1f%%", weighted_pct)), hjust = -0.15, size = 3.6) +
  scale_fill_manual(values = c(`TRUE` = ACCENT, `FALSE` = GREY), guide = "none") +
  scale_x_continuous(labels = label_percent(scale = 1), expand = expansion(mult = c(0, 0.12))) +
  labs(title = "Nearly 1 in 4 federal employees plans to leave for another job within a year",
       subtitle = "\"Are you considering leaving your organization within the next year, and if so, why?\"",
       x = "Share of federal workforce (weighted)", y = NULL,
       caption = paste(src, "\"Other reason\" is excluded from the models: the public file has no separate retirement option, and this answer rises from 8% (10 years' service or less) to 22% (20+ years), consistent with retirement."))
save(p1, "1_leaving_reasons.png", h = 4)

# ---- 2. Leave rate by how employees rate each driver --------------------------------
dd <- d[!is.na(leave_for_job)]
drivers <- names(nice)
fav <- rbindlist(lapply(drivers, function(v) {
  x <- dd[[v]]
  band <- fifelse(x <= 2.5, "Unfavorable (1-2)", fifelse(x >= 3.5, "Favorable (4-5)", "Neutral (3)"))
  dd[!is.na(x), .(leave = weighted.mean(leave_for_job, weight)), by = .(band = band[!is.na(x)])][, var := v]
}))
fav[, band := factor(band, levels = c("Unfavorable (1-2)", "Neutral (3)", "Favorable (4-5)"))]
gap <- dcast(fav, var ~ band, value.var = "leave")
gap[, ratio := `Unfavorable (1-2)` / `Favorable (4-5)`]
fwrite(gap, "output/tables/leave_rate_by_driver_rating.csv")
fav[, label := factor(nice[var], levels = nice[gap[order(ratio), var]])]
p2 <- ggplot(fav, aes(leave, label, colour = band)) +
  geom_line(aes(group = label), colour = LIGHT, linewidth = 2) +
  geom_point(size = 3) +
  scale_colour_manual(values = c("Unfavorable (1-2)" = ACCENT, "Neutral (3)" = GREY, "Favorable (4-5)" = DARK), name = NULL) +
  scale_x_continuous(labels = label_percent(), limits = c(0, NA)) +
  labs(title = sprintf("Unhappy employees are %.0f-%.0fx as likely to plan to leave as satisfied ones",
                       min(gap$ratio), max(gap$ratio)),
       subtitle = "Share intending to leave for another job, by how employees rate each part of their work",
       x = "Intend to leave for another job (weighted)", y = NULL, caption = src) +
  theme(legend.position = "top")
save(p2, "2_leave_rate_by_driver.png", h = 5)

# ---- 3. Odds ratios (adjusted) ----------------------------------------------------------
or <- fread("output/tables/logistic_odds_ratios.csv")
lab <- c(nice, `teleworkFrequent/remote` = "Telework: frequent/remote (vs on-site)",
         `teleworkInfrequent (1-2 days)` = "Telework: 1-2 days (vs on-site)",
         `teleworkChooses not to` = "Telework: chooses not to (vs on-site)",
         `supervisor_statusSupervisor/manager` = "Supervisor/manager (vs non-supervisor)",
         `age_groupUnder 40` = "Under 40 (vs 40+)", `tenure11-20 years` = "Tenure 11-20 yrs (vs <=10)",
         `tenureMore than 20 years` = "Tenure 20+ yrs (vs <=10)", sexFemale = "Female (vs male)",
         `militaryMilitary service` = "Military service (vs none)", disabilityYes = "Disability (vs none)")
or <- or[term %in% names(lab)]
or[, label := lab[term]]
or[, type := fifelse(term %in% names(nice), "Workplace rating (per 1-point higher score)", "Employee characteristic")]
or[, label := factor(label, levels = label[order(type, -odds_ratio)])]
p3 <- ggplot(or, aes(odds_ratio, label, colour = odds_ratio < 1)) +
  geom_vline(xintercept = 1, colour = "grey40") +
  geom_errorbarh(aes(xmin = ci_low, xmax = ci_high), height = 0) +
  geom_point(size = 2.5) +
  geom_text(aes(label = sprintf("%.2f", odds_ratio)), vjust = -0.8, size = 2.9, show.legend = FALSE) +
  scale_colour_manual(values = c(`TRUE` = DARK, `FALSE` = ACCENT), guide = "none") +
  scale_x_log10() +
  facet_grid(type ~ ., scales = "free_y", space = "free_y") +
  labs(title = "Every workplace rating lowers the odds of leaving; meaningful work and pay matter most",
       subtitle = "Survey-weighted logistic regression, odds ratio with 95% CI (log scale); adjusted for all variables shown and agency",
       x = "Odds ratio for intending to leave for another job", y = NULL,
       caption = paste(src, "n = 543,267 with complete ratings. All VIFs < 3.")) +
  theme(strip.text = element_text(face = "bold", hjust = 0))
save(p3, "3_odds_ratios.png", w = 9.5, h = 7)

# ---- 4. Telework: raw vs adjusted ----------------------------------------------------------
tg <- fread("output/tables/leave_rate_by_group.csv")[variable == "telework" & group != "Not reported"]
tw_or <- fread("output/tables/logistic_odds_ratios.csv")[grepl("^telework", term) & !grepl("Not reported", term)]
tw_or[, group := sub("^telework", "", term)]
tw <- merge(tg, rbind(tw_or[, .(group, odds_ratio, ci_low, ci_high)],
                      data.table(group = "On-site (no telework)", odds_ratio = 1, ci_low = 1, ci_high = 1)), by = "group")
tw[, group := factor(group, levels = c("On-site (no telework)", "Infrequent (1-2 days)", "Frequent/remote", "Chooses not to"))]
fwrite(tw, "output/tables/telework_raw_vs_adjusted.csv")
twl <- rbind(tw[, .(group, panel = "Raw: share intending to leave (%)", value = leave_pct, lo = NA_real_, hi = NA_real_)],
             tw[, .(group, panel = "Adjusted: odds ratio vs on-site", value = odds_ratio, lo = ci_low, hi = ci_high)])
twl[, panel := factor(panel, levels = c("Raw: share intending to leave (%)", "Adjusted: odds ratio vs on-site"))]
p4 <- ggplot(twl, aes(value, group)) +
  geom_col(data = twl[panel == "Raw: share intending to leave (%)"], fill = GREY, width = 0.6) +
  geom_text(data = twl[panel == "Raw: share intending to leave (%)"], aes(label = sprintf("%.1f%%", value)), hjust = -0.15, size = 3.3) +
  geom_vline(data = data.frame(panel = factor("Adjusted: odds ratio vs on-site", levels = levels(twl$panel)), x = 1),
             aes(xintercept = x), colour = "grey40") +
  geom_pointrange(data = twl[panel == "Adjusted: odds ratio vs on-site"], aes(xmin = lo, xmax = hi), colour = DARK) +
  geom_text(data = twl[panel == "Adjusted: odds ratio vs on-site"], aes(label = sprintf("%.2f", value)), vjust = -0.9, size = 3.1) +
  facet_wrap(~panel, scales = "free_x") +
  scale_x_continuous(expand = expansion(mult = c(0, 0.15))) +
  labs(title = "On-site staff are most likely to plan to leave, but not because they are on-site",
       subtitle = "Raw rates favour teleworkers; once workplace ratings are held equal, teleworkers are slightly MORE likely to plan to leave",
       x = NULL, y = NULL,
       caption = paste(src, "Adjusted model includes the workplace ratings, demographics and agency.")) +
  theme(strip.text = element_text(face = "bold", hjust = 0))
save(p4, "4_telework_raw_vs_adjusted.png", h = 4.2)

# ---- 5. Models: comparison + calibration ---------------------------------------------------
mc <- fread("output/tables/model_comparison.csv")
cal <- fread("output/tables/calibration.csv")
p5 <- ggplot(cal, aes(predicted, observed, colour = model)) +
  geom_abline(linetype = "dashed", colour = "grey50") +
  geom_line() + geom_point(size = 2) +
  scale_colour_manual(values = c("Logistic regression" = DARK, "Random forest" = ACCENT), name = NULL,
                      labels = sprintf("%s (AUC %.3f, PR-AUC %.3f, Brier %.3f)", mc$model, mc$roc_auc_mean, mc$pr_auc_mean, mc$brier_mean)) +
  scale_x_continuous(labels = label_percent()) + scale_y_continuous(labels = label_percent()) +
  coord_equal() +
  labs(title = "Random forest adds almost nothing over logistic regression",
       subtitle = "Calibration by decile of predicted risk (out-of-fold); dashed line = perfect calibration",
       x = "Predicted risk of intending to leave", y = "Observed share",
       caption = "5-fold CV repeated twice on a 100,000-respondent random sample; metrics are means over 10 folds.") +
  theme(legend.position = "bottom", legend.direction = "vertical")
save(p5, "5_model_calibration.png", w = 7, h = 7)

# ---- 6. SHAP importance vs logistic -------------------------------------------------------
si <- fread("output/tables/shap_vs_logistic_importance.csv")
si <- si[group %in% c(names(nice), "telework", "tenure", "age_group", "military", "sex", "disability", "supervisor_status", "agency")]
si[, label := fifelse(group %in% names(nice), nice[group], tools::toTitleCase(gsub("_", " ", group)))]
si[, is_driver := group %in% names(nice)]
si[, label := factor(label, levels = label[order(mean_abs_shap)])]
p6 <- ggplot(si, aes(mean_abs_shap, label, fill = is_driver)) +
  geom_col(width = 0.7) +
  scale_fill_manual(values = c(`TRUE` = DARK, `FALSE` = GREY), labels = c(`TRUE` = "Workplace rating", `FALSE` = "Employee characteristic / agency"), name = NULL) +
  labs(title = "What the random forest relies on: workplace ratings, not demographics",
       subtitle = "Mean |SHAP value| (impact on predicted probability), 3,000 held-out respondents",
       x = "Mean absolute SHAP value", y = NULL,
       caption = sprintf("Ranking of the 8 workplace ratings agrees with the logistic regression (Spearman rho = %.2f).",
                         jsonlite::fromJSON("output/tables/ml_summary.json")$spearman_shap_vs_logistic_drivers)) +
  theme(legend.position = "top")
save(p6, "6_shap_importance.png", h = 5.5)

# ---- 7. Scenarios ------------------------------------------------------------------------
sc <- fread("output/tables/scenarios.csv")
sc[, label := factor(nice[driver], levels = nice[sc[order(reduction_pts), driver]])]
p7 <- ggplot(sc, aes(reduction_pts, label)) +
  geom_col(fill = DARK, width = 0.65) +
  geom_text(aes(label = sprintf("-%.1f pts  (~%s employees)", reduction_pts, comma(round(employees_represented, -3)))),
            hjust = -0.05, size = 3.2) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.6))) +
  labs(title = "Pay, meaningful work and senior leadership offer the biggest retention gains",
       subtitle = sprintf("Modelled drop in intent to leave (baseline %.1f%%) if staff rating each area below 'agree' rated it like satisfied staff",
                          sc$baseline_pct[1]),
       x = "Reduction in share intending to leave (percentage points)", y = NULL,
       caption = "Associational what-if from the adjusted logistic model, one area at a time; not a causal estimate.")
save(p7, "7_retention_scenarios.png", h = 4.5)

# ---- 8. Agencies --------------------------------------------------------------------------
codebook <- unzip("data/raw/2024_opm_fevs_prdf_revised.zip", list = TRUE)$Name
cb <- grep("Codebook", codebook, value = TRUE)
tmp <- tempfile(fileext = ".xlsx"); writeBin(unzip("data/raw/2024_opm_fevs_prdf_revised.zip", cb, exdir = tempdir()) |> readBin("raw", 1e7), tmp)
ag_names <- as.data.table(read_excel(tmp, sheet = "Agency Variable"))
setnames(ag_names, c("agency", "agency_name"))
ag <- dd[, .(leave = weighted.mean(leave_for_job, weight), n = .N), by = agency][ag_names, on = "agency", nomatch = 0]
ag <- ag[n >= 1000 & agency != "XX"]
fwrite(ag[order(-leave)], "output/tables/leave_rate_by_agency.csv")
overall <- dd[, weighted.mean(leave_for_job, weight)]
ag[, agency_name := factor(agency_name, levels = agency_name[order(leave)])]
p8 <- ggplot(ag, aes(leave, agency_name, fill = leave > overall)) +
  geom_col(width = 0.75) +
  geom_vline(xintercept = overall, linetype = "dashed", colour = "grey30") +
  annotate("text", x = overall, y = 1, label = sprintf(" Government-wide %.1f%%", 100 * overall), hjust = 0, size = 3, vjust = -0.5) +
  geom_text(aes(label = percent(leave, 0.1)), hjust = -0.1, size = 2.7) +
  scale_fill_manual(values = c(`TRUE` = ACCENT, `FALSE` = DARK), guide = "none") +
  scale_x_continuous(labels = label_percent(), expand = expansion(mult = c(0, 0.1))) +
  labs(title = sprintf("Intent to leave ranges from %.0f%% to %.0f%% across agencies", 100 * min(ag$leave), 100 * max(ag$leave)),
       subtitle = "Share intending to leave for another job, agencies with 1,000+ respondents",
       x = "Intend to leave for another job (weighted)", y = NULL, caption = src) +
  theme(axis.text.y = element_text(size = 8))
save(p8, "8_agencies.png", h = 8)
cat("Charts written to output/figures/\n")
