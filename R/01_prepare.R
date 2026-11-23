# ==============================================================================
# 01_prepare.R: read the 2024 OPM FEVS Public Release Data File, recode it
# using the official codebook, and build the analysis dataset.
#
# Input : data/raw/2024_opm_fevs_prdf_revised.zip (OPM, public domain)
# Output: data/fevs2024_analysis.csv.gz, output/tables/data_audit.csv
# ==============================================================================
suppressPackageStartupMessages(library(data.table))

zip <- "data/raw/2024_opm_fevs_prdf_revised.zip"
csv <- grep("PRDF.*\\.csv$", unzip(zip, list = TRUE)$Name, value = TRUE)
raw <- fread(cmd = sprintf("unzip -p '%s' '%s'", zip, csv), colClasses = "character")
stopifnot(nrow(raw) == 674207L)          # OPM: 674,207 government-wide respondents

# ---- Item recoding ------------------------------------------------------------
# Likert items are 1-5 (5 = most positive). "X" (Do not know / No basis to judge)
# is not a point on the scale, so it is treated as missing, as OPM does when
# computing percent positive.
items <- grep("^Q[0-9]+$", names(raw), value = TRUE)
items <- setdiff(items, "Q91")           # Q91 (telework) is categorical
for (q in items) set(raw, j = q, value = suppressWarnings(as.numeric(raw[[q]])))

d <- data.table(
  id     = raw$RandomID,
  weight = as.numeric(raw$POSTWT),
  agency = raw$agency
)

# ---- Outcome (DLEAVING) --------------------------------------------------------
# A = No; B = Yes, other; C = Yes, another federal job; D = Yes, job outside government
d[, leaving_reason := factor(raw$DLEAVING, levels = c("A", "C", "D", "B"),
                             labels = c("Not leaving", "Another federal job",
                                        "Job outside government", "Other reason"))]
# Primary outcome: intends to leave FOR ANOTHER JOB (C or D) vs not leaving (A).
# "Other reason" (B) is excluded: in the 2024 file it pools retirement with any
# other reason, which is a different decision from changing jobs. (OPM's own
# telework brief likewise models leaving "excluding retirement".)
d[, leave_for_job := fifelse(raw$DLEAVING %in% c("C", "D"), 1L,
                     fifelse(raw$DLEAVING == "A", 0L, NA_integer_))]

# ---- Workplace measures (official FEVS index/dimension items) -------------------
mean_items <- function(cols) rowMeans(as.matrix(raw[, ..cols]), na.rm = TRUE)
d[, supervisor   := mean_items(c("Q48", "Q50", "Q51", "Q52", "Q54"))]       # EEI Supervisors subindex
d[, senior_leaders := mean_items(c("Q57", "Q58", "Q59", "Q61", "Q62"))]     # EEI Leaders Lead subindex
d[, intrinsic_work := mean_items(c("Q2", "Q3", "Q4", "Q6", "Q7"))]          # EEI Intrinsic Work Experience
d[, pay_satisfaction  := raw$Q71]
d[, recognition       := raw$Q69]   # satisfaction with recognition
d[, involvement       := raw$Q67]   # satisfaction with involvement in decisions
d[, workload_ok       := raw$Q5]    # "My workload is reasonable"
d[, skill_development := raw$Q1]    # real opportunity to improve skills
d[, job_satisfaction  := raw$Q70]   # used descriptively; overlaps the outcome conceptually
for (v in c("supervisor", "senior_leaders", "intrinsic_work"))
  set(d, which(is.nan(d[[v]])), v, NA_real_)

# ---- Telework and demographics (masked values kept as "Not reported") ---------
nr <- function(x, levels, labels) {
  f <- factor(x, levels = c(levels, ""), labels = c(labels, "Not reported"))
  f[is.na(f)] <- "Not reported"
  f
}
d[, telework := nr(raw$Q91, c("1", "2", "3", "4"),
                   c("Frequent/remote", "Infrequent (1-2 days)", "On-site (no telework)", "Chooses not to"))]
d[, telework := relevel(telework, ref = "On-site (no telework)")]
d[, supervisor_status := nr(raw$DSUPER, c("A", "B"), c("Non-supervisor", "Supervisor/manager"))]
d[, age_group := nr(raw$DAGEGRP, c("A", "B"), c("Under 40", "40 or older"))]
d[, tenure    := nr(raw$DFEDTEN, c("A", "B", "C"), c("10 years or fewer", "11-20 years", "More than 20 years"))]
d[, sex       := nr(raw$DSEX, c("A", "B"), c("Male", "Female"))]
d[, military  := nr(raw$DMIL, c("A", "B"), c("Military service", "No military service"))]
d[, disability := nr(raw$DDIS, c("A", "B"), c("Yes", "No"))]
d[, race      := nr(raw$DRNO, c("A", "B", "C", "D"), c("Black", "White", "Asian", "Other groups"))]
d[, hispanic  := nr(raw$DHISP, c("A", "B"), c("Yes", "No"))]

# ---- Audit ---------------------------------------------------------------------
audit <- data.table(
  check = c("respondents", "sum_of_weights", "leaving_missing",
            "primary_outcome_n", "primary_outcome_excluded_other_reason",
            "complete_cases_core_measures"),
  value = c(nrow(d), round(sum(d$weight)), sum(is.na(d$leaving_reason)),
            sum(!is.na(d$leave_for_job)), sum(d$leaving_reason == "Other reason", na.rm = TRUE),
            d[!is.na(leave_for_job), sum(complete.cases(.SD)),
              .SDcols = c("supervisor", "senior_leaders", "intrinsic_work", "pay_satisfaction",
                          "recognition", "involvement", "workload_ok", "skill_development")])
)
fwrite(audit, "output/tables/data_audit.csv")
fwrite(d, "data/fevs2024_analysis.csv.gz")
print(audit)
