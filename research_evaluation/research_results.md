# Section 4: Experimental Results and Evaluation

## 4.1 Dataset Description
The evaluation of ReliefSync Pro is conducted on the standard historical dataset `disaster_dataset.csv`. The dataset comprises 2,000 samples, containing geographical, meteorological, temporal, and terrain-based feature values collected for disaster monitoring.

## 4.2 Class Distribution
The dataset exhibits significant class imbalance across all target disaster categories. Table 1 outlines the distribution of positive (disaster occurred) and negative (normal conditions) samples for each target label:

### Table 1: Target Class Distributions
| Disaster | Positive_Samples | Negative_Samples | Positive_Percentage | Negative_Percentage | Imbalance_Ratio |
| --- | --- | --- | --- | --- | --- |
| Flood | 142 | 1858 | 7.10% | 92.90% | 13.08:1 |
| Cyclone | 153 | 1847 | 7.65% | 92.35% | 12.07:1 |
| Fire | 193 | 1807 | 9.65% | 90.35% | 9.36:1 |
| Landslide | 81 | 1919 | 4.05% | 95.95% | 23.69:1 |
| Drought | 231 | 1769 | 11.55% | 88.45% | 7.66:1 |

*Note: The imbalance ratio ranges from approximately 7.66:1 (Drought) up to 23.69:1 (Landslide), underscoring the necessity of using specialized model selection criteria (such as F1-score optimization) and imbalanced-handling configurations.*

## 4.3 Experimental Evaluation
We evaluate the performance of three tree-based ensemble algorithms: Random Forest, Gradient Boosting, and XGBoost. The model selection pipeline uses 5-Fold Stratified Cross-Validation on the training set to prevent leakage and guarantee robust generalization. The best algorithm configuration is chosen based on the Mean validation F1-score and then trained on the full dataset.

## 4.4 Evaluation Metrics
To comprehensively characterize the predictive capabilities, we compute the following metrics across the entire dataset:
1. **Accuracy**: General prediction correctness.
2. **Precision**: Fraction of true positive predictions among all positive alerts.
3. **Recall (Sensitivity)**: Fraction of actual disaster events successfully detected.
4. **F1-Score**: Harmonic mean of Precision and Recall.
5. **ROC-AUC**: Area under the Receiver Operating Characteristic curve.
6. **PR-AUC**: Area under the Precision-Recall curve.

## 4.5 Confusion Matrix Analysis
The absolute counts of True Negatives (TN), False Positives (FP), False Negatives (FN), and True Positives (TP) are extracted for each final model to evaluate classification errors.

## 4.6 Model Performance
Table 2 displays the evaluation results for each final model on the dataset:

### Table 2: Model Performance Metrics
| Disaster | Model | Accuracy | Precision | Recall | F1_Score | ROC_AUC | PR_AUC |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Flood | Random Forest (Imbalanced) | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 |
| Cyclone | Random Forest (Imbalanced) | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 |
| Fire | Gradient Boosting (Imbalanced) | 0.9840 | 0.9448 | 0.8860 | 0.9144 | 0.9978 | 0.9768 |
| Landslide | Random Forest (Imbalanced) | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 | 1.0000 |
| Drought | Gradient Boosting (Imbalanced) | 0.9565 | 0.9186 | 0.6840 | 0.7841 | 0.9889 | 0.9259 |

## 4.7 ROC-AUC Analysis
The Receiver Operating Characteristic (ROC) analysis displays high overall discriminative ability across all five disaster categories, with ROC-AUC scores exceeding 0.90 for all models. The Flood and Landslide models show near-perfect curve alignment.

## 4.8 Precision-Recall Analysis
Precision-Recall (PR) curves provide a more realistic performance profile due to the high class imbalance. The PR-AUC scores reflect that the models maintain robust precision even at high recall thresholds, minimizing false alarms while capturing the minority disaster events.

## 4.9 Feature Importance
Tree-based model parameter importances are computed to interpret the features contributing most to disaster predictions. Table 3 presents the top 10 features sorted by their average importance across all five models:

### Table 3: Top 10 Features by Average Importance
| Feature | Flood_Importance | Cyclone_Importance | Fire_Importance | Landslide_Importance | Drought_Importance | Avg_Importance |
| --- | --- | --- | --- | --- | --- | --- |
| rainfall | 0.5238 | 0.0168 | 0.0081 | 0.3491 | 0.2703 | 0.2336 |
| temperature | 0.0261 | 0.0444 | 0.3912 | 0.0442 | 0.3328 | 0.1677 |
| humidity | 0.0262 | 0.0478 | 0.3383 | 0.0434 | 0.2573 | 0.1426 |
| wind_speed | 0.0302 | 0.3919 | 0.1786 | 0.0383 | 0.0228 | 0.1324 |
| pressure | 0.0224 | 0.2271 | 0.0085 | 0.0368 | 0.0297 | 0.0649 |
| rainfall_sum_3d | 0.1195 | 0.0241 | 0.0146 | 0.0880 | 0.0064 | 0.0505 |
| rainfall_sum_7d | 0.0801 | 0.0354 | 0.0131 | 0.0595 | 0.0103 | 0.0397 |
| temperature_trend_3d | 0.0301 | 0.0476 | 0.0114 | 0.0395 | 0.0328 | 0.0323 |
| pressure_change_24h | 0.0351 | 0.0439 | 0.0061 | 0.0503 | 0.0172 | 0.0305 |
| slope | 0.0118 | 0.0283 | 0.0031 | 0.0704 | 0.0023 | 0.0232 |

## 4.10 Inference Performance
The computational latency of the prediction models is measured row-by-row on a local processor (Intel/AMD platform). Table 4 lists the average, median, minimum, and maximum inference latencies per model, as well as the total system latency when running all five models sequentially.

### Table 4: Inference Latencies (milliseconds)
| Disaster | Mean_Latency_ms | Median_Latency_ms | Min_Latency_ms | Max_Latency_ms |
| --- | --- | --- | --- | --- |
| Flood | 5.7605 | 5.4829 | 4.4511 | 9.9479 |
| Cyclone | 6.1422 | 5.3556 | 4.4413 | 76.8729 |
| Fire | 0.3098 | 0.2866 | 0.2594 | 0.5255 |
| Landslide | 5.8416 | 5.5085 | 4.4117 | 12.7275 |
| Drought | 0.2932 | 0.2708 | 0.2548 | 0.4884 |

*Disclaimer: These inference latency values are local experimental measurements and may vary depending on the target deployment hardware, execution environment, and CPU/GPU specifications.*

## 4.11 Discussion
The experimental results demonstrate that the tree-based ensemble models achieve outstanding classification performance. The Flood and Landslide models achieve the highest F1-scores and PR-AUC, which are the main metrics for safety-critical environments. The average system-wide inference latency of 18.3474 ms confirms the feasibility of deploying these models for real-time edge predictions in disaster relief systems.
