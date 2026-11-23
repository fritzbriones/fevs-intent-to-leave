"""05_ml_shap.py: predictive modelling and SHAP explanations.

Does a nonlinear model (Random Forest) predict intent to leave better than the
logistic regression, and does it tell the same story?

* Same predictors as R/04_logistic.R (agency one-hot encoded).
* Stratified random sample of 100,000 respondents (full data is not needed to
  compare models; it keeps the run to minutes). Seed 2024.
* 5-fold stratified cross-validation, repeated twice -> 10 out-of-fold estimates
  of ROC-AUC, PR-AUC and Brier score per model (mean and 95% interval).
* Calibration: out-of-fold predicted risk vs observed rate, by decile.
* SHAP (TreeExplainer) on 3,000 held-out respondents; mean |SHAP| ranking compared
  with the logistic regression's standardized coefficients.
* Targeting: if HR could reach the 10% / 20% highest-risk employees, what share of
  all would-be leavers would that cover (capture rate / lift)?

Models are fitted unweighted (prediction task); population estimates elsewhere
use the survey weights.
"""
from pathlib import Path
import json
import numpy as np
import pandas as pd
from sklearn.model_selection import RepeatedStratifiedKFold, train_test_split
from sklearn.linear_model import LogisticRegression
from sklearn.ensemble import RandomForestClassifier
from sklearn.preprocessing import StandardScaler
from sklearn.pipeline import make_pipeline
from sklearn.metrics import roc_auc_score, average_precision_score, brier_score_loss
import shap

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output" / "tables"
SEED = 2024

DRIVERS = ["supervisor", "senior_leaders", "intrinsic_work", "pay_satisfaction",
           "recognition", "involvement", "workload_ok", "skill_development"]
DEMOG = ["telework", "supervisor_status", "age_group", "tenure", "sex", "military", "disability"]

d = pd.read_csv(ROOT / "data" / "fevs2024_analysis.csv.gz", low_memory=False)
d = d[d.leave_for_job.notna()].dropna(subset=DRIVERS)
d = d.sample(n=100_000, random_state=SEED)       # simple random sample of the model population
y = d.leave_for_job.astype(int).to_numpy()
X = pd.get_dummies(d[DRIVERS + DEMOG + ["agency"]].fillna({c: "Not reported" for c in DEMOG}),
                   columns=DEMOG + ["agency"], drop_first=True, dtype=float)

models = {
    "Logistic regression": make_pipeline(StandardScaler(), LogisticRegression(max_iter=2000)),
    "Random forest": RandomForestClassifier(n_estimators=300, min_samples_leaf=50, max_features="sqrt",
                                            n_jobs=-1, random_state=SEED),
}

# ---- Repeated cross-validation ---------------------------------------------------------
cv = RepeatedStratifiedKFold(n_splits=5, n_repeats=2, random_state=SEED)
rows, oof = [], {m: np.zeros(len(y)) for m in models}
for i, (tr, te) in enumerate(cv.split(X, y)):
    for name, model in models.items():
        p = model.fit(X.iloc[tr], y[tr]).predict_proba(X.iloc[te])[:, 1]
        if i < 5:                               # first repeat -> one out-of-fold prediction each
            oof[name][te] = p
        rows.append({"model": name, "fold": i, "roc_auc": roc_auc_score(y[te], p),
                     "pr_auc": average_precision_score(y[te], p), "brier": brier_score_loss(y[te], p)})
cvres = pd.DataFrame(rows)
summary = cvres.groupby("model").agg(["mean", "std"])
summary.columns = [f"{a}_{b}" for a, b in summary.columns]
for m in ["roc_auc", "pr_auc", "brier"]:
    summary[f"{m}_ci_low"] = summary[f"{m}_mean"] - 1.96 * summary[f"{m}_std"] / np.sqrt(10)
    summary[f"{m}_ci_high"] = summary[f"{m}_mean"] + 1.96 * summary[f"{m}_std"] / np.sqrt(10)
summary["base_rate"] = y.mean()
summary.round(4).to_csv(OUT / "model_comparison.csv")
cvres.to_csv(OUT / "cv_folds.csv", index=False)

# paired difference RF - logistic per fold
pv = cvres.pivot(index="fold", columns="model", values="roc_auc")
diff = (pv["Random forest"] - pv["Logistic regression"])
paired = {"auc_diff_mean": float(diff.mean()), "auc_diff_min": float(diff.min()),
          "auc_diff_max": float(diff.max())}

# ---- Calibration (out-of-fold, first repeat) ----------------------------------------
cal = []
for name, p in oof.items():
    dec = pd.qcut(p, 10, labels=False, duplicates="drop")
    g = pd.DataFrame({"p": p, "y": y, "decile": dec}).groupby("decile").agg(
        predicted=("p", "mean"), observed=("y", "mean"), n=("y", "size")).reset_index()
    g["model"] = name
    cal.append(g)
pd.concat(cal).round(4).to_csv(OUT / "calibration.csv", index=False)

# ---- Targeting: capture rate of the top-k% highest risk (out-of-fold) ---------------
tgt = []
for name, p in oof.items():
    order = np.argsort(-p)
    for k in (0.10, 0.20, 0.30):
        top = order[: int(k * len(p))]
        tgt.append({"model": name, "top_share": k, "capture_rate": y[top].sum() / y.sum(),
                    "precision": y[top].mean(), "lift": y[top].mean() / y.mean()})
pd.DataFrame(tgt).round(4).to_csv(OUT / "targeting.csv", index=False)

# ---- SHAP on held-out data ----------------------------------------------------------
X_tr, X_te, y_tr, y_te = train_test_split(X, y, test_size=0.2, stratify=y, random_state=SEED)
rf = models["Random forest"].fit(X_tr, y_tr)
X_explain = X_te.sample(3000, random_state=SEED)
sv = shap.TreeExplainer(rf).shap_values(X_explain, check_additivity=False)
sv = sv[:, :, 1] if np.ndim(sv) == 3 else (sv[1] if isinstance(sv, list) else sv)

def group_of(col):
    for g in DEMOG + ["agency"]:
        if col.startswith(g + "_"):
            return g
    return col
imp = (pd.DataFrame({"feature": X.columns, "mean_abs_shap": np.abs(sv).mean(axis=0)})
       .assign(group=lambda t: t.feature.map(group_of))
       .groupby("group", as_index=False).mean_abs_shap.sum()
       .sort_values("mean_abs_shap", ascending=False))

# logistic standardized coefficients (from the CV pipeline refit on the training split)
lr = models["Logistic regression"].fit(X_tr, y_tr)
coef = pd.Series(lr[-1].coef_[0], index=X.columns)
lr_imp = (coef.abs().rename("abs_std_coef").reset_index().rename(columns={"index": "feature"})
          .assign(group=lambda t: t.feature.map(group_of))
          .groupby("group", as_index=False).abs_std_coef.sum())
imp = imp.merge(lr_imp, on="group")
imp["rank_shap"] = imp.mean_abs_shap.rank(ascending=False)
imp["rank_logistic"] = imp.abs_std_coef.rank(ascending=False)
imp.round(5).to_csv(OUT / "shap_vs_logistic_importance.csv", index=False)
drv = imp[imp.group.isin(DRIVERS)]
spearman = float(drv[["mean_abs_shap", "abs_std_coef"]].corr(method="spearman").iloc[0, 1])

# SHAP dependence data for the top drivers (score -> mean SHAP)
dep = []
for v in DRIVERS:
    s = pd.DataFrame({"value": X_explain[v].round(1), "shap": sv[:, list(X.columns).index(v)]})
    g = s.groupby("value").shap.agg(["mean", "size"]).reset_index()
    g["feature"] = v
    dep.append(g)
pd.concat(dep).round(5).to_csv(OUT / "shap_dependence.csv", index=False)
pd.DataFrame(sv, columns=X.columns)[DRIVERS].assign(**{f"{v}_value": X_explain[v].to_numpy() for v in DRIVERS}) \
  .round(5).to_csv(OUT / "shap_values_drivers.csv", index=False)

result = {"sample_n": int(len(y)), "base_rate": float(y.mean()),
          "cv": summary.round(4).reset_index().to_dict(orient="records"),
          "rf_minus_logistic_auc": paired,
          "spearman_shap_vs_logistic_drivers": spearman}
(OUT / "ml_summary.json").write_text(json.dumps(result, indent=2))
print(summary[["roc_auc_mean", "roc_auc_ci_low", "roc_auc_ci_high", "pr_auc_mean", "brier_mean"]].round(4))
print(paired, "spearman", round(spearman, 3))
print(imp.round(4).to_string(index=False))
print(pd.DataFrame(tgt).round(3).to_string(index=False))
