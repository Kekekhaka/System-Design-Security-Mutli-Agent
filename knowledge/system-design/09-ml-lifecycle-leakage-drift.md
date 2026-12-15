# ML lifecycle: point-in-time features, time splits, calibration, cold start, SHAP, MLflow, drift

## Building
- Point-in-time correctness: compute each feature as of the prediction time (as-of joins).
  Any value from after that moment is leakage and inflates offline scores.
- Split by time: train on earlier periods, validate and test on later ones.
- Split by group: one customer, patient or device never sits in both training and test data.
- Fit preprocessing (scalers, imputers, target encoding) on the training fold only; fitting
  on the full dataset leaks the test set into training and inflates scores.
- Beat a simple baseline (a rule, the last value or a popularity model) on the agreed metric.

## Scores people rely on
- Calibration: check a reliability curve and the Brier score; calibrate with Platt scaling
  or isotonic regression on held-out data.
- Cold start: a defined fallback (prior, popularity, rule) for new users or items, flagged.
- Explanations: SHAP values explain the model's output, not causes in the world, and mislead
  when features are strongly correlated.

## Operating
- Track every run (code version, data version, parameters, metrics) and promote models
  through a registry (for example MLflow), never by copying files.
- Champion / challenger: write the promotion rule (metric, margin, minimum sample, period)
  before the test; run the challenger in shadow or on a small share; rollback in one step.
- Drift: monitor input drift (for example population stability index) and outcome drift
  against the training baseline, with thresholds that trigger review or retraining.

## Further reading
- scikit-learn probability calibration: https://scikit-learn.org/stable/modules/calibration.html
- SHAP documentation: https://shap.readthedocs.io/en/latest/
- MLflow documentation: https://mlflow.org/docs/latest/
- freeCodeCamp, common pitfalls (leakage, target encoding):
  https://www.freecodecamp.org/news/common-pitfalls-to-avoid-when-analyzing-and-modeling-data/
- freeCodeCamp, local ML platform (drift, point-in-time joins, tracking):
  https://www.freecodecamp.org/news/build-end-to-end-ml-platform-locally-from-experiment-tracking-to-cicd/
- GeeksforGeeks machine learning (learning reference):
  https://www.geeksforgeeks.org/machine-learning/machine-learning-tutorial/
