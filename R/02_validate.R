# ==============================================================================
# 02_validate.R: reproduce OPM's published 2024 governmentwide results from the
# public data file. If these match, the file, the weights and the recoding are
# being used correctly.
#
# Published values: OPM press release, 17 Oct 2024, and the 2024 Technical Report.
# Percent positive = weighted share answering 4 or 5 among valid 1-5 answers
# ("Do not know"/"No basis to judge" excluded), as defined by OPM.
# ==============================================================================
suppressPackageStartupMessages(library(data.table))

zip <- "data/raw/2024_opm_fevs_prdf_revised.zip"
csv <- grep("PRDF.*\\.csv$", unzip(zip, list = TRUE)$Name, value = TRUE)
raw <- fread(cmd = sprintf("unzip -p '%s' '%s'", zip, csv), colClasses = "character")
w <- as.numeric(raw$POSTWT)

pct_pos <- function(q) {
  x <- suppressWarnings(as.numeric(raw[[q]]))
  ok <- !is.na(x)
  100 * sum(w[ok] * (x[ok] >= 4)) / sum(w[ok])
}
index <- function(items) mean(sapply(items, pct_pos))

eei <- mean(c(index(c("Q57", "Q58", "Q59", "Q61", "Q62")),     # Leaders Lead
              index(c("Q48", "Q50", "Q51", "Q52", "Q54")),     # Supervisors
              index(c("Q2", "Q3", "Q4", "Q6", "Q7"))))         # Intrinsic Work Experience

checks <- data.table(
  measure = c("Respondents", "Employee Engagement Index (EEI)", "Employee Experience Index (EXI)",
              "Q51 Supervisor treats me with respect", "Q52 Trust and confidence in supervisor",
              "Q48 Supervisors support employee development", "Q20 Work unit meets customer needs",
              "Q21 Work unit contributes to agency performance", "Q89 Identify with organization's mission",
              "Q90 Work contributes to the common good"),
  published = c(674207, 73, 74, 87, 78, 79, 88, 86, 79, 92),
  reproduced = c(nrow(raw), eei, index(c("Q86", "Q87", "Q88", "Q89", "Q90")),
                 pct_pos("Q51"), pct_pos("Q52"), pct_pos("Q48"), pct_pos("Q20"),
                 pct_pos("Q21"), pct_pos("Q89"), pct_pos("Q90")),
  source = c("2024 Technical Report, Table 3/4", rep("OPM press release, 17 Oct 2024", 9))
)
checks[, reproduced_rounded := round(reproduced)]
checks[, match := reproduced_rounded == published]
fwrite(checks, "output/tables/validation_vs_opm.csv")
print(checks[, .(measure, published, reproduced = round(reproduced, 2), match)])
if (!all(checks$match)) stop("Validation failed: reproduced values differ from OPM's published figures")
cat("\nAll", nrow(checks), "checks match OPM's published figures.\n")
