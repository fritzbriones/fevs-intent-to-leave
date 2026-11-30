# Why Federal Employees Plan to Leave: Attrition-Risk Analysis of the 2024 FEVS

> 📝 **[Read the one-page decision memo](DECISION_MEMO.md)**: the recommendation, expected impact, risks and next step for decision-makers.

**Business question:** which employee characteristics and workplace experiences are associated with federal employees planning to leave their organization, and where should agencies act first?

**Data:** OPM's **2024 Federal Employee Viewpoint Survey** (FEVS) public release file. It has **674,207 real respondents** across the U.S. federal workforce (41% response rate) and survey weights that represent 1.65 million employees.
**Methods:** survey-weighted statistics in **R** (`survey`), and machine learning with SHAP in **Python** (`scikit-learn`, `shap`).

![Leave rate by workplace rating](output/figures/2_leave_rate_by_driver.png)

## Key findings

1. **About 1 in 4 federal employees (24.4%) plans to leave for another job within a year.** Most of them (20.3 of the 24.4 points) want **another federal job**; only 4.1% plan to leave government. The retention problem is mostly about **agencies losing staff to each other**.
2. **Workplace experience matters far more than who people are.** Every demographic difference is small (Cramér's V at most 0.10). Workplace ratings show large gaps between those planning to leave and those staying (Cohen's d −0.60 to −0.87). Employees who rate their work as unmeaningful plan to leave at **70%**, versus **19%** for those who find it meaningful.
3. **Meaningful work and pay are the strongest adjusted drivers.** Each 1-point higher rating (on the 1–5 scale) is associated with lower odds of planning to leave:
   - meaningful work: **OR 0.70**
   - pay satisfaction: **0.73**
   - senior leaders: **0.82**
   - involvement in decisions: **0.84**
   - workload: **0.88**
   - supervisor: **0.89**
   - recognition: **0.91**
   - skill development: **0.92**

   These are adjusted for demographics, telework and agency, and all VIFs are below 3.
4. **The telework result reverses once workplace ratings are held equal.** On-site staff are the most likely to plan to leave (34.0% vs 22.9% for frequent/remote teleworkers), matching OPM's own analysis. With workplace ratings held equal, teleworkers are slightly *more* likely to plan to leave (OR 1.26–1.35). On-site staff's higher raw rate comes from their poorer workplace experience, not from being on-site.
5. **A random forest adds almost nothing over logistic regression.** The cross-validated AUC is 0.798 vs 0.796, and logistic regression is slightly better on PR-AUC and Brier score. SHAP agrees with the regression that workplace ratings dominate (Spearman ρ = 0.81 across the 8 drivers).
6. **The model concentrates risk.** The 20% of employees with the highest predicted risk contain **48%** of all those planning to leave (2.4× lift).
7. **Defense departments have the highest intent to leave:** Air Force 37.5%, other DoD agencies 34.4%, Navy 32.7%, Army 32.2%. GSA, EPA and Commerce are lowest at about 15–16%.

## Recommendations

| # | Action | Evidence |
|---|---|---|
| 1 | **Treat internal mobility as the main retention channel.** Use stay interviews, internal career paths and cross-agency talent-sharing data. | 83% of employees planning to leave for a job want another *federal* job. |
| 2 | **Use the pay levers agencies control:** retention incentives, special salary rates and promotion paths (base GS pay is set by law). | Pay has the largest modelled gain: −5.0 points, about 67,000 employees. |
| 3 | **Invest in meaningful work and senior-leader credibility.** Improve how talents are used, link work to the mission, and have leaders communicate goals. | −3.8 and −3.2 points in the what-if scenarios; adjusted ORs 0.70 and 0.82. |
| 4 | **Prioritize the defense departments.** | Air Force, DoD agencies, Navy and Army are all above 32%, vs 27.9% government-wide. |
| 5 | **Don't justify return-to-office (or telework) policy with raw retention rates.** | The telework association reverses once workplace experience is accounted for. |
| 6 | **Use risk scores for *aggregate* targeting of units,** not to single out individuals. | The top 20% risk group holds 48% of would-be leavers. FEVS is anonymous, and individual scoring would breach that trust. |

## Charts

| | |
|---|---|
| ![](output/figures/1_leaving_reasons.png) | ![](output/figures/3_odds_ratios.png) |
| ![](output/figures/4_telework_raw_vs_adjusted.png) | ![](output/figures/7_retention_scenarios.png) |
| ![](output/figures/5_model_calibration.png) | ![](output/figures/6_shap_importance.png) |

![Agencies](output/figures/8_agencies.png)

## Data validation: the file reproduces OPM's published results

Before any analysis, `R/02_validate.R` recomputes OPM's published 2024 government-wide figures from the raw file. **All 10 match** (`output/tables/validation_vs_opm.csv`):

| Measure | OPM published | Reproduced |
|---|---|---|
| Respondents | 674,207 | 674,207 |
| Employee Engagement Index | 73 | 72.97 |
| Employee Experience Index | 74 | 74.40 |
| Supervisor treats me with respect (Q51) | 87% | 87.05% |
| Trust and confidence in supervisor (Q52) | 78% | 77.77% |
| Supervisors support development (Q48) | 79% | 79.48% |
| Work unit meets customer needs (Q20) | 88% | 87.70% |
| Work unit contributes to performance (Q21) | 86% | 85.88% |
| Identify with the mission (Q89) | 79% | 79.09% |
| Work contributes to the common good (Q90) | 92% | 91.95% |

Sources: the [OPM press release (17 Oct 2024)](https://www.opm.gov/news/releases/2024/10/opm-releases-2024-federal-employee-viewpoint-survey-results/) and the [2024 FEVS Technical Report](https://www.opm.gov/fevs/reports/technical-reports/).

## Methods

**Outcome.** The outcome comes from the question *"Are you considering leaving your organization within the next year, and if so, why?"* It is coded **1** for "Yes, to take another job" (inside or outside government) and **0** for "No". "Yes, other" (12.4%) is excluded. The public file has no separate retirement option, and that answer rises from 8% (≤10 years of service) to 22% (20+ years), so it largely reflects retirement, which is a different decision. OPM's own telework brief also models leaving *excluding retirement*.

**Predictors** use the official FEVS index and dimension items, each on the 1–5 scale; "Do not know" counts as missing, as in OPM's scoring:
- Supervisor index: Q48, Q50, Q51, Q52, Q54
- Senior leaders index: Q57, Q58, Q59, Q61, Q62
- Meaningful (intrinsic) work index: Q2, Q3, Q4, Q6, Q7
- Single items: pay satisfaction (Q71), recognition (Q69), involvement (Q67), workload (Q5) and skill development (Q1)

Telework (Q91), demographics and agency are also included. Job satisfaction (Q70) is shown descriptively but kept out of the model, because it is nearly the outcome itself. FEVS has no salary variable, so **satisfaction with pay stands in for income.**

**Survey design.** Estimates use OPM's full-sample weights with Taylor-linearization standard errors, as in OPM's technical report. Agency serves as strata, since OPM's internal strata aren't in the public file.

**Masked demographics.** OPM blanks demographics for respondents whose work-unit profile has fewer than 5 people. This masking isn't random, so masked values are kept as an explicit **"Not reported"** category rather than dropped.

| Step | Method |
|---|---|
| Descriptives | Weighted shares by reason and by group (`output/tables/leave_rate_by_group.csv`) |
| Categorical vs outcome | Rao–Scott design-based chi-square + Cramér's V |
| Continuous vs outcome | Design-based t-test + weighted Cohen's d; design-based Wilcoxon/Mann–Whitney (50,000 random subsample) + weighted rank-biserial r |
| Multiple testing | Holm correction across all 27 tests |
| Regression | Survey-weighted logistic regression (quasibinomial), odds ratios with 95% CIs, agency fixed effects, n = 543,267 |
| Multicollinearity | Generalized VIF; all below 3 (`output/tables/vif.csv`) |
| Prediction | Logistic regression vs Random Forest, 5-fold CV ×2 on a 100,000 random sample; ROC-AUC, PR-AUC, Brier score, calibration by decile |
| Explanation | SHAP (TreeExplainer) on 3,000 held-out respondents, compared with logistic coefficients |
| Business sizing | Associational what-if scenarios from the adjusted model; top-k% capture rate |

With 557,000 respondents nearly every p-value is below 0.001. **The conclusions rest on effect sizes and confidence intervals, not significance.**

## Limitations

- **Intent is not turnover.** The outcome is stated intention. Research links it to actual leaving, but it isn't the same thing.
- **The data are cross-sectional and associational.** The odds ratios and what-if scenarios describe associations, not effects of interventions.
- **Common-method variance.** Predictors and outcome come from the same survey, which can inflate their associations.
- **Machine-learning models are unweighted.** They predict for respondents; all population estimates use the weights.
- **"Not reported" groups have higher intent (about 34%).** Masking happens more in small units, so this category partly reflects work-unit size.

## Reproduce

```bash
# R >= 4.3 with: data.table, survey, car, ggplot2, scales, readxl, jsonlite, stringr
# Python >= 3.10 with: pandas, numpy, scikit-learn, shap
bash run_all.sh        # about 10 minutes on 2 cores
```

The raw file is included: `data/raw/2024_opm_fevs_prdf_revised.zip` (OPM, public domain). The SHA-256 is `123871eaccd7216870d482f0f3f4fa3c62d63832fa05f2e8ddc47960d9d62ec9`. The analysis file `data/fevs2024_analysis.csv.gz` is regenerated by step 1.

| Script | Does |
|---|---|
| `R/01_prepare.R` | Recode with the official codebook and build the analysis file |
| `R/02_validate.R` | Check 10 figures against OPM's published results (stops if any differ) |
| `R/03_tests.R` | Weighted descriptives, chi-square, t-test, Mann–Whitney, effect sizes, Holm |
| `R/04_logistic.R` | Survey-weighted logistic regression, odds ratios, VIF, what-if scenarios |
| `python/05_ml_shap.py` | Logistic vs Random Forest (CV, calibration, targeting) and SHAP |
| `R/06_charts.R` | All figures |

## Data source and license

U.S. Office of Personnel Management, **2024 OPM Federal Employee Viewpoint Survey, Public Release Data File** (revised file `2024_OPM_FEVS_PRDF_rv20261007.csv`), [opm.gov/fevs/public-data-file](https://www.opm.gov/fevs/public-data-file/). It is a U.S. government work in the public domain. Code is MIT-licensed.
