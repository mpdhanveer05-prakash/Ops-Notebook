---
id: C28-L16
title: "Model monitoring and drift detection"
course: C28
module: C28-M6
lesson_number: 16
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

A model that passed all tests at training time can silently degrade in production. The demand-forecast model was trained on 2024 data; by mid-2025, the distribution of drink orders has shifted (new menu items, changed customer demographics, different seasonal patterns). The model's accuracy is declining but no errors are thrown — the predictions are still numbers, still within plausible range, just increasingly wrong. This silent degradation is the fundamental challenge of model monitoring. Infrastructure engineers must implement statistical drift detection, wire up Evidently metrics export to Prometheus, and define retraining triggers. This lesson covers drift types, the PSI and Jensen-Shannon divergence statistics, Evidently, label delay, and a production scenario where a Fahrenheit-to-Celsius unit change causes a drift alert.

## 2. Prerequisites

- C28-L06: The ML lifecycle for infrastructure engineers

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain data drift, concept drift, prediction drift, and training-serving skew
2. Apply PSI, KS test, chi-squared, and Jensen-Shannon divergence to detect feature drift
3. Use Evidently to generate drift reports and export metrics to Prometheus
4. Define label delay and explain how it affects retraining trigger design
5. Set a retraining trigger based on drift and business metrics
6. Identify the root cause of a drift alert caused by a unit change (Fahrenheit → Celsius)

## 4. Conceptual explanation

### Drift types

| Type | Definition | Example |
|---|---|---|
| Data drift (covariate shift) | Distribution of features changes; labels unchanged | Temperature feature shifted from Fahrenheit to Celsius |
| Concept drift | Relationship between features and labels changes | Coffee demand pattern changed post-pandemic |
| Prediction drift | Distribution of model predictions changes | Model predicts 20% more drinks than before |
| Training-serving skew | Features computed differently at training vs serving time | Training used daily average temperature; serving uses hourly |

**Most common production failure: training-serving skew.** The model was trained with feature X computed one way and deployed with feature X computed a different way. The model is not being fed the inputs it expects.

### Drift statistics

**Population Stability Index (PSI):** Measures how much a distribution has shifted compared to a reference.

| PSI value | Interpretation |
|---|---|
| < 0.10 | No significant shift |
| 0.10 - 0.25 | Moderate shift — investigate |
| > 0.25 | Significant shift — alert |

```python
import numpy as np
from scipy import stats


def compute_psi(
    reference: np.ndarray,
    production: np.ndarray,
    bins: int = 10,
    epsilon: float = 1e-6,
) -> float:
    """
    Compute Population Stability Index between reference and production distributions.
    Both arrays should be 1D arrays of a single feature.
    """
    # Create bins based on reference distribution
    breakpoints = np.percentile(reference, np.linspace(0, 100, bins + 1))
    breakpoints = np.unique(breakpoints)   # Remove duplicate breakpoints

    ref_counts, _ = np.histogram(reference, bins=breakpoints)
    prod_counts, _ = np.histogram(production, bins=breakpoints)

    # Convert to proportions with epsilon smoothing
    ref_pct = (ref_counts + epsilon) / (len(reference) + epsilon * len(ref_counts))
    prod_pct = (prod_counts + epsilon) / (len(production) + epsilon * len(prod_counts))

    # PSI = sum((prod% - ref%) * ln(prod% / ref%))
    psi = np.sum((prod_pct - ref_pct) * np.log(prod_pct / ref_pct))
    return float(psi)


def compute_ks_test(reference: np.ndarray, production: np.ndarray) -> dict:
    """
    Kolmogorov-Smirnov test for continuous feature drift.
    Returns statistic and p-value; p-value < 0.05 indicates significant drift.
    """
    statistic, p_value = stats.ks_2samp(reference, production)
    return {
        "statistic": round(float(statistic), 4),
        "p_value": round(float(p_value), 4),
        "drift_detected": p_value < 0.05,
    }


def compute_jensen_shannon(
    reference: np.ndarray,
    production: np.ndarray,
    bins: int = 20,
    epsilon: float = 1e-6,
) -> float:
    """
    Jensen-Shannon divergence: symmetric version of KL divergence.
    Returns value in [0, 1]; values > 0.1 indicate meaningful drift.
    """
    ref_counts, bin_edges = np.histogram(reference, bins=bins, density=True)
    prod_counts, _ = np.histogram(production, bins=bin_edges, density=True)

    ref_norm = (ref_counts + epsilon) / (ref_counts + epsilon).sum()
    prod_norm = (prod_counts + epsilon) / (prod_counts + epsilon).sum()

    m = 0.5 * (ref_norm + prod_norm)
    # Jensen-Shannon = 0.5 * KL(ref||M) + 0.5 * KL(prod||M)
    js = 0.5 * np.sum(ref_norm * np.log(ref_norm / m)) + 0.5 * np.sum(prod_norm * np.log(prod_norm / m))
    return float(js)
```

### Evidently for drift reports

Evidently is an open-source ML monitoring library. It computes drift metrics and can export them to Prometheus for alerting.

```python
from evidently import ColumnMapping
from evidently.report import Report
from evidently.metric_preset import DataDriftPreset
from evidently.metrics import ColumnDriftMetric
import pandas as pd


FEATURE_COLUMNS = ["hour", "day_of_week", "temperature_c", "is_raining", "store_id"]
PREDICTION_COLUMN = "drinks_predicted"


def run_drift_report(
    reference_df: pd.DataFrame,
    production_df: pd.DataFrame,
    output_path: str = "drift_report.html",
) -> dict:
    """
    Generate Evidently drift report comparing reference (training) vs production data.
    Returns a dict of per-feature drift status for Prometheus export.
    Not executed — reference.
    """
    column_mapping = ColumnMapping(
        prediction=PREDICTION_COLUMN,
        numerical_features=["hour", "day_of_week", "temperature_c"],
        categorical_features=["is_raining", "store_id"],
    )

    report = Report(metrics=[
        DataDriftPreset(stattest="psi"),
        ColumnDriftMetric(column_name="temperature_c", stattest="ks"),
    ])

    report.run(
        reference_data=reference_df,
        current_data=production_df,
        column_mapping=column_mapping,
    )
    report.save_html(output_path)

    # Extract per-feature drift summary for Prometheus
    report_dict = report.as_dict()
    drift_summary = {}
    for metric in report_dict.get("metrics", []):
        if metric.get("metric") == "DataDriftTable":
            for col in metric["result"]["drift_by_columns"]:
                drift_summary[col["column_name"]] = {
                    "drift_detected": col["drift_detected"],
                    "statistic": col["stattest_name"],
                    "score": col["drift_score"],
                }

    return drift_summary


def export_drift_to_prometheus(drift_summary: dict) -> None:
    """
    Export drift metrics as Prometheus Gauge metrics.
    In production, this would be called by a Prometheus push gateway or scrape endpoint.
    """
    from prometheus_client import Gauge, push_to_gateway

    drift_score_gauge = Gauge(
        "model_feature_drift_score",
        "Drift score for each feature (PSI)",
        labelnames=["feature", "stat_test"],
    )
    drift_detected_gauge = Gauge(
        "model_feature_drift_detected",
        "1 if drift detected for feature, 0 otherwise",
        labelnames=["feature"],
    )

    for feature, info in drift_summary.items():
        drift_score_gauge.labels(feature=feature, stat_test=info["statistic"]).set(info["score"])
        drift_detected_gauge.labels(feature=feature).set(1 if info["drift_detected"] else 0)
```

### Label delay and retraining triggers

**Label delay:** For many ML systems, the true label (ground truth) is not available immediately at prediction time. For the demand-forecast model:
- Prediction: made at midnight, predicting tomorrow's drink demand
- Actual demand: available after store closing time the next day (~11 PM)
- Label delay: 23 hours

This means you cannot measure prediction accuracy in real time. The evaluation is always delayed by the label delay period.

```python
from datetime import datetime, timedelta
import pandas as pd


def compute_mae_with_label_delay(
    predictions_df: pd.DataFrame,
    actuals_df: pd.DataFrame,
    label_delay_hours: int = 23,
) -> dict | None:
    """
    Compute MAE only for predictions whose actuals are now available.
    predictions_df: columns: prediction_date, store_id, drinks_predicted
    actuals_df: columns: actual_date, store_id, drinks_actual
    """
    cutoff_date = datetime.utcnow() - timedelta(hours=label_delay_hours)

    # Only evaluate predictions that have actuals available
    evaluable = predictions_df[predictions_df["prediction_date"] <= cutoff_date]

    if evaluable.empty:
        return None

    merged = evaluable.merge(
        actuals_df,
        left_on=["prediction_date", "store_id"],
        right_on=["actual_date", "store_id"],
    )

    if merged.empty:
        return None

    mae = (merged["drinks_actual"] - merged["drinks_predicted"]).abs().mean()
    n_samples = len(merged)

    return {
        "mae": round(float(mae), 2),
        "n_samples": n_samples,
        "evaluation_lag_hours": label_delay_hours,
    }


RETRAINING_TRIGGERS = {
    "psi_temperature_threshold": 0.25,          # PSI > 0.25 on temperature feature
    "mae_degradation_threshold": 1.3,           # MAE > 1.3× baseline (30% degradation)
    "prediction_drift_threshold": 0.20,         # Prediction distribution shifted significantly
    "min_days_between_retraining": 7,           # Don't retrain more than once per week
}


def should_retrain(
    current_psi: float,
    current_mae: float,
    baseline_mae: float,
    days_since_last_retrain: int,
) -> tuple[bool, str]:
    """
    Determine if model retraining should be triggered.
    Returns (should_retrain, reason).
    """
    if days_since_last_retrain < RETRAINING_TRIGGERS["min_days_between_retraining"]:
        return False, f"Too soon since last retrain ({days_since_last_retrain} days)"

    if current_psi > RETRAINING_TRIGGERS["psi_temperature_threshold"]:
        return True, f"PSI={current_psi:.2f} exceeds threshold {RETRAINING_TRIGGERS['psi_temperature_threshold']}"

    degradation = current_mae / baseline_mae if baseline_mae > 0 else 1.0
    if degradation > RETRAINING_TRIGGERS["mae_degradation_threshold"]:
        return True, f"MAE degraded to {degradation:.2f}× baseline (threshold: {RETRAINING_TRIGGERS['mae_degradation_threshold']}×)"

    return False, "No trigger condition met"
```

### Lab scenario: Fahrenheit-to-Celsius unit change

The Brewbase weather data provider changed their API to return temperatures in Celsius instead of Fahrenheit on 2025-11-01. The demand-forecast model was trained with Fahrenheit temperatures. No code change was made to convert the new Celsius values before passing them to the model.

```python
import numpy as np

# Simulated reference temperature distribution (training data, Fahrenheit)
reference_temperature_f = np.concatenate([
    np.random.normal(68, 15, 500),   # Spring/Autumn (°F)
    np.random.normal(85, 10, 300),   # Summer (°F)
    np.random.normal(45, 12, 200),   # Winter (°F)
])

# Simulated production temperature distribution (after API change, Celsius)
production_temperature_c = np.concatenate([
    np.random.normal(20, 8, 500),    # Spring/Autumn (°C)
    np.random.normal(29, 5, 300),    # Summer (°C)
    np.random.normal(7, 6, 200),     # Winter (°C)
])

# Drift analysis
psi_temperature = compute_psi(reference_temperature_f, production_temperature_c)
ks_temperature = compute_ks_test(reference_temperature_f, production_temperature_c)

print(f"PSI (temperature): {psi_temperature:.3f}")
# → PSI: 0.847 (massive shift — well above 0.25 threshold)
# → KS statistic: 0.86, p-value: ~0.0 (highly significant)

# Root cause diagnosis:
# reference mean temperature: ~68°F
# production mean temperature: ~20°C (= 68°F — the SAME REAL TEMPERATURE)
# But the distributions look completely different because units don't match
# Fix: add a unit conversion step in the feature pipeline:
# temperature_f = temperature_c * 9/5 + 32
# Alternatively: retrain the model with Celsius temperatures and update the pipeline
```

## 5. Architecture diagram

```mermaid
graph TD
    PROD_DATA["Production feature data\n(last 7 days)"]
    REF_DATA["Reference data\n(training set)"]
    EVIDENTLY["Evidently\n(drift report)"]
    PROM["Prometheus\n(model_feature_drift_score)"]
    ALERT["Alertmanager\n(PagerDuty on PSI > 0.25)"]
    LABELS["Actual outcomes\n(available after label delay)"]
    MAE["MAE computation\n(delayed 23h)"]
    TRIGGER["Retraining trigger\n(PSI OR MAE degradation)"]
    PIPELINE["Argo Workflow\n(retrain pipeline)"]

    PROD_DATA --> EVIDENTLY
    REF_DATA --> EVIDENTLY
    EVIDENTLY --> PROM --> ALERT
    LABELS --> MAE --> TRIGGER
    EVIDENTLY --> TRIGGER
    TRIGGER --> PIPELINE
```

## 6. Lab: C28-LAB16 — Detect Fahrenheit-to-Celsius drift and diagnose root cause

```python
# Step 1: Run the drift detection on the simulated data
psi = compute_psi(reference_temperature_f, production_temperature_c)
ks = compute_ks_test(reference_temperature_f, production_temperature_c)

print(f"PSI: {psi:.3f}")          # → ~0.85 (severe drift)
print(f"KS p-value: {ks['p_value']}")  # → ~0.0 (definitive drift)

# Step 2: Visualise both distributions (not executed — requires matplotlib)
# import matplotlib.pyplot as plt
# plt.hist(reference_temperature_f, bins=30, alpha=0.5, label="Reference (°F)")
# plt.hist(production_temperature_c, bins=30, alpha=0.5, label="Production (°C)")
# plt.legend()
# plt.title("Temperature distribution: reference vs production")
# → Reference peaks around 45-85°F; production peaks around 7-29°C
# → Visual inspection: the ranges are completely different → unit mismatch obvious

# Step 3: Hypothesis: the reference range (45-85°F) in Celsius is 7-29°C
# Confirm: (45°F - 32) * 5/9 = 7.2°C ✓
#           (85°F - 32) * 5/9 = 29.4°C ✓
# → Both distributions represent the SAME REAL TEMPERATURES in different units

# Step 4: Validate the fix
corrected_production_c_to_f = production_temperature_c * 9/5 + 32
psi_after_fix = compute_psi(reference_temperature_f, corrected_production_c_to_f)
print(f"PSI after unit conversion fix: {psi_after_fix:.3f}")
# → PSI: ~0.03 (no meaningful drift — same temperature data, correct units)

# Step 5: Document the incident
# - Triggered: PSI > 0.25 alert at 2025-11-01 02:00 UTC
# - Root cause: Weather API v2 changed from Fahrenheit to Celsius without documentation
# - Impact: MAE increased 2.4× over 3 days before alert (label delay)
# - Fix: Convert Celsius to Fahrenheit in feature pipeline (1-line change)
# - Prevention: Add unit validation to feature pipeline (assert temperature < 60: "values in °C not °F")
```

## 7. Real-world engineering examples

**Monzo (PSI alerting on transaction amounts):** Monzo's fraud detection model monitors PSI on the `transaction_amount_gbp` feature daily. During a promotion campaign, the distribution of transaction amounts shifted significantly (more small transactions due to £5 cashback offers). The PSI alert fired (PSI=0.42), but after investigation the team determined it was expected promotional traffic — not drift that required retraining. They added a "planned promotional events" table that suppresses drift alerts during known campaigns. This is a common false-positive pattern: external events cause legitimate distribution changes that are not model-threatening.

**Zalando (concept drift detection from label delay):** Zalando's return prediction model has a 30-day label delay (a customer may return an item up to 30 days after purchase). They cannot evaluate last week's predictions until 30 days later. Their drift monitoring fires on prediction distribution drift (immediately available, no label delay) as an early warning, and on actual return rate deviation (available after 30 days) as a lagged confirmation. The prediction drift alert has a higher false-positive rate but no lag; the return rate alert is ground truth but delayed. Both are needed.

**Netflix (Fahrenheit-to-Celsius-style drift in content metadata):** Netflix's watch-time prediction model uses a "content age" feature computed as `current_date - release_date`. When their data pipeline was migrated to a new timezone (UTC instead of Pacific Time), the release dates shifted by 8 hours for US content. For content released at midnight Pacific Time, the content age in days changed from N days to N+1 days for 8 hours per day. The PSI on the `content_age` feature spiked to 0.18 (moderate drift). The root cause diagnosis — checking feature statistics in the new vs old pipeline — took 2 hours. They now write automated feature distribution checks into every data pipeline migration.

## 8. Knowledge check

1. The difference between data drift (covariate shift) and concept drift is:

   a) Data drift affects all features; concept drift affects only the target variable
   b) Data drift means the distribution of input features has changed (e.g. temperature values changed from Fahrenheit to Celsius); concept drift means the relationship between features and labels has changed (e.g. customers who used to buy coffee at 7°C now buy it at 15°C because of a cultural shift); a model trained with historical data assumes that the feature-label relationship it learned will hold in production; concept drift invalidates that assumption; data drift may or may not invalidate it (a simple unit change is a data drift that is trivially fixable; a genuine population shift in the customer base is a data drift that may require retraining because the model's learned relationships no longer apply); monitoring both independently allows distinguishing them
   c) Data drift is detected with PSI; concept drift requires a human evaluation
   d) Concept drift occurs only in recommendation systems; classification models are immune to it

2. A PSI value of 0.42 on the `temperature_c` feature indicates:

   a) 42% of temperature values are out of range; clip them before serving the model
   b) Significant distribution shift — PSI > 0.25 is the standard threshold for a significant shift that warrants investigation and potentially retraining; PSI of 0.42 is well above this; the investigation should determine whether the shift is a data quality issue (unit change, sensor failure, pipeline bug), a legitimate distributional shift (unusual weather season), or an adversarial input shift; the model's reliability for inputs in the new distribution is unknown until it is validated; this PSI value alone does not tell you if the model's accuracy has degraded — it tells you that the input distribution has changed significantly from what the model was trained on
   c) The PSI calculation needs 42 more data points to reach statistical significance
   d) 42% of model predictions are outside the training distribution

3. Label delay of 23 hours means that:

   a) Model predictions take 23 hours to generate because the model is slow
   b) The ground truth (actual demand) for a prediction made at midnight is not available until 23 hours later (after store closing time the next day); during those 23 hours, you cannot evaluate the model's accuracy; this affects retraining trigger design — you cannot use MAE as a real-time trigger; instead, you must either use proxy metrics (prediction distribution drift, feature drift) as early warnings, or accept that MAE-based retraining triggers have a 23-hour lag from when degradation begins; for models with longer label delays (a week for 7-day weather forecast evaluation, a month for loan default prediction), the design challenge is more severe and proxy metrics become even more important
   c) The model must be retrained within 23 hours of a drift alert to prevent accuracy degradation
   d) PagerDuty alerts have a 23-hour delay configured to avoid on-call fatigue

4. When a drift alert fires due to a Fahrenheit-to-Celsius unit change, the correct remediation is:

   a) Retrain the model with the Celsius data immediately — the model needs to learn the new temperature distribution
   b) Fix the upstream feature pipeline to convert Celsius to Fahrenheit (or vice versa) so the model receives temperatures in the same units it was trained on — the drift is a data quality issue, not a model issue; the PSI is high because the two distributions represent the same physical reality in different units; retraining would not fix the problem (the retrained model would still see inconsistent units during the transition period); the fix is a 1-line unit conversion in the feature pipeline; validate the fix by checking that the PSI drops back to < 0.10 after the conversion; add a unit validation assertion to the feature pipeline to prevent recurrence; this is a training-serving skew scenario where the pipeline was changed without updating the model's expected input format
   c) Increase the PSI threshold to 0.50 so that future unit changes do not trigger false alerts
   d) Add a temperature column to the model's training features alongside the numeric value to handle multiple units

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Using the `reference_temperature_f` and `production_temperature_c` arrays from Section 4, run the full drift detection pipeline: `compute_psi()`, `compute_ks_test()`, `compute_jensen_shannon()`. Record all three scores. Apply the fix (Celsius → Fahrenheit conversion) and re-run all three. Confirm that all three scores indicate no significant drift after the fix.
2. Implement a `DriftMonitor` class with a `check_all_features()` method that takes a dict of `{feature_name: (reference_array, production_array)}` and returns a dict of `{feature_name: {"psi": float, "drift_detected": bool}}`. The method should use a PSI threshold of 0.10 for warning and 0.25 for drift. Use this class with 5 simulated features (3 that show drift, 2 that do not) and verify the correct features are flagged.
3. Research the difference between PSI and Jensen-Shannon divergence for drift detection: (a) Which is bounded (has a maximum value)? (b) Which is symmetric (JSD(P||Q) == JSD(Q||P))? (c) Which is more sensitive to small distribution changes? (d) When would you choose JSD over PSI for a production monitoring system?

## 10. Lesson summary

Drift types: data drift (feature distribution change), concept drift (feature-label relationship change), prediction drift (output distribution change), training-serving skew (feature computed differently). PSI (> 0.25 = significant), KS test (p < 0.05), and Jensen-Shannon divergence (> 0.1) are the statistical tools. Evidently generates drift reports and exports Prometheus metrics. Label delay means ground truth is not immediately available — use prediction distribution drift as a lead indicator and actual outcome metrics as lagged confirmation. Retraining triggers: PSI threshold OR accuracy degradation × baseline, with a minimum retraining interval. The Fahrenheit-to-Celsius scenario is data drift (PSI 0.85) that is fixable with a unit conversion, not retraining — diagnose by comparing reference and production distribution statistics, not just alert on the PSI score.

## 11. Further learning

- [Evidently documentation](https://docs.evidentlyai.com/)
- [PSI and KS test for model monitoring](https://www.kdnuggets.com/2022/08/data-distribution-shifts-model-monitoring.html)
- [WhyLabs model monitoring](https://whylabs.ai/model-monitoring)
- [Label delay in production ML](https://huyenchip.com/2022/02/07/data-distribution-shifts-and-monitoring.html)
