#!/usr/bin/env bash
# Full pipeline: prepare -> validate against OPM -> tests -> logistic -> ML/SHAP -> charts
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output/tables output/figures
for s in R/01_prepare.R R/02_validate.R R/03_tests.R R/04_logistic.R; do
  echo "=== $s"; Rscript "$s"
done
echo "=== python/05_ml_shap.py"; python3 python/05_ml_shap.py
echo "=== R/06_charts.R"; Rscript R/06_charts.R
echo "Done. Tables in output/tables, figures in output/figures."
