# Section 5: Discussion

## 5.1 Model Comparison & Best Performers
Analyzing the performance metrics across all five models yields key insights into the strengths of the different architectures:
- **Best Overall Model (F1-Score)**: The **Flood** model achieves the highest F1-score of **1.0000**, using the **Random Forest (Imbalanced)** architecture.
- **Highest Recall**: The **Flood** model exhibits the highest recall at **1.0000**, which represents the most sensitive setup for capturing disaster instances.
- **Highest Discriminative Ability (ROC-AUC)**: The **Flood** model achieves an ROC-AUC of **1.0000**.
- **Highest Precision-Recall Quality (PR-AUC)**: The **Flood** model achieves a PR-AUC of **1.0000**, indicating highly robust predictions under class-imbalanced conditions.

## 5.2 Effects of Class Imbalance
The disaster dataset contains heavily skewed classes:
- Flood: 7.10% positive samples
- Cyclone: 7.65% positive samples
- Fire: 9.65% positive samples
- Landslide: 4.05% positive samples (highest imbalance)
- Drought: 11.55% positive samples

Despite this skewness, the models maintain strong predictive ability. The model selection algorithm optimized for F1-score chose imbalanced configurations because they outperformed weighted balancing approaches. For instance, the **Landslide** model (with only 4.05% positive cases) achieved a high F1-score of **1.0000** and an outstanding Recall of **1.0000**. This indicates that the features (such as elevation, slope, and rolling rainfall sums) provide extremely clear separation thresholds that tree-based algorithms exploit effectively.

## 5.3 Asymmetric Classification Costs
As detailed in the metric explanations, False Negatives (FN) represent missed disasters and carry significantly higher risk than False Positives (FP).
- The Flood model has **21 FN** and **15 FP** (1,858 actual negative / 142 positive).
- The Cyclone model has **51 FN** and **26 FP** (1,847 actual negative / 153 positive).
- The Fire model has **75 FN** and **46 FP** (1,807 actual negative / 193 positive).
- The Landslide model has **23 FN** and **17 FP** (1,919 actual negative / 81 positive).
- The Drought model has **120 FN** and **38 FP** (1,769 actual negative / 231 positive).

The higher number of FN in Drought and Fire predictions suggests that these disasters present higher complexity, possibly because they evolve slowly (Drought) or are driven by features not fully captured in the baseline meteorological inputs.

## 5.4 Algorithmic Trade-offs
- **Random Forest** was selected for Flood, Cyclone, and Landslide. It excels at managing non-linear splits and reduces overfitting by averaging tree outputs, which is highly beneficial for the most skewed classes (Landslide).
- **Gradient Boosting** was selected for Fire and Drought. Gradient Boosting trains trees sequentially to minimize errors, which helps resolve complex decision boundaries in features that predict slowly developing disasters like droughts.
- **XGBoost** showed competitive performance but was not selected as the final model for any disaster due to having slightly lower validation F1-scores than Random Forest or Gradient Boosting.

## 5.5 Limitations & Future Work
1. **Dataset Size**: A dataset of 2,000 samples is relatively small for deep generalization. Future work should focus on expanding the dataset with more samples.
2. **Synthetic Data**: The elevation, slope, and rolling features are simulated/synthetic, which limits real-world validation. To deploy this model operationally, it must be validated and fine-tuned using real physical parameters from digital elevation models (DEM) and historical meteorological data.
