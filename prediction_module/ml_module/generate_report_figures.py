import os
import json
import torch
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns
from sklearn.metrics import roc_curve, auc, precision_recall_curve, average_precision_score
import joblib

# Import project modules
from neural_architecture import AttentionGRUDisasterModel
from sequence_builder import (
    prepare_spatiotemporal_data, SpatiotemporalDataset,
    DISASTERS, DYNAMIC_FEATURES, STATIC_FEATURES
)

# Set high-quality style
plt.style.use('seaborn-v0_8-whitegrid' if 'seaborn-v0_8-whitegrid' in plt.style.available else 'default')
plt.rcParams['font.family'] = 'sans-serif'
plt.rcParams['font.sans-serif'] = ['DejaVu Sans', 'Arial', 'Helvetica']
plt.rcParams['axes.edgecolor'] = '#CCCCCC'
plt.rcParams['axes.linewidth'] = 1.0

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATASET_PATH = os.path.join(BASE_DIR, 'data', 'disaster_dataset_3yr.csv')
MODEL_DIR = os.path.join(BASE_DIR, 'models')
OUTPUT_DIR = os.path.join(BASE_DIR, 'figures')
os.makedirs(OUTPUT_DIR, exist_ok=True)

DISASTER_NAMES = {
    'flood': 'Flood',
    'cyclone': 'Cyclone',
    'fire': 'Wildfire',
    'landslide': 'Landslide',
    'drought': 'Drought'
}

COLORS = {
    'flood': '#1f77b4',     # Deep Blue
    'cyclone': '#00a896',   # Teal / Cyan
    'fire': '#e63946',      # Crimson Red
    'landslide': '#8338ec', # Purple
    'drought': '#f4a261'    # Amber / Ochre
}

# ==========================================
# FIGURE 3: CLASS DISTRIBUTION
# ==========================================
def generate_fig3_class_distribution():
    print("Generating Figure 3: Class Distribution...")
    df = pd.read_csv(DATASET_PATH)
    total_records = len(df)
    
    # Class counts
    hazard_counts = {}
    hazard_percentages = {}
    for d in DISASTERS:
        if d in df.columns:
            count = int(df[d].sum())
            hazard_counts[DISASTER_NAMES[d]] = count
            hazard_percentages[DISASTER_NAMES[d]] = (count / total_records) * 100

    # Also compute co-occurrence / zero hazard samples
    hazard_matrix = df[DISASTERS].values
    no_hazard_count = int(np.sum(hazard_matrix.sum(axis=1) == 0))
    multi_hazard_count = int(np.sum(hazard_matrix.sum(axis=1) > 1))
    
    fig, ax = plt.subplots(figsize=(9, 5.5), dpi=300)
    
    hazard_labels = list(hazard_counts.keys())
    counts = list(hazard_counts.values())
    bar_colors = [COLORS[d] for d in DISASTERS]
    
    bars = ax.bar(hazard_labels, counts, color=bar_colors, width=0.55, edgecolor='#333333', linewidth=1.2, alpha=0.9, zorder=3)
    
    # Add values and percentages on top of bars
    for bar, count, d in zip(bars, counts, DISASTERS):
        pct = (count / total_records) * 100
        height = bar.get_height()
        ax.annotate(f'{count:,}\n({pct:.1f}%)',
                    xy=(bar.get_x() + bar.get_width() / 2, height),
                    xytext=(0, 6),  # 6 points vertical offset
                    textcoords="offset points",
                    ha='center', va='bottom', fontsize=11, fontweight='bold', color='#222222')
    
    ax.set_title('Figure 3 — Hazard Class Distribution Across Multi-Year Dataset', fontsize=14, fontweight='bold', pad=20)
    ax.set_xlabel('Hazard Category', fontsize=12, fontweight='bold', labelpad=10)
    ax.set_ylabel('Sample Count (Positive Occurrences)', fontsize=12, fontweight='bold', labelpad=10)
    
    # Upper y-limit with headroom
    ax.set_ylim(0, max(counts) * 1.25)
    ax.grid(axis='y', linestyle='--', alpha=0.6, zorder=0)
    ax.spines['top'].set_visible(False)
    ax.spines['right'].set_visible(False)
    
    # Add subtitle / dataset summary badge
    summary_text = (f"Total Dataset Records: {total_records:,} across 10 locations (3-Year Time-Series)\n"
                    f"No Hazard: {no_hazard_count:,} ({no_hazard_count/total_records*100:.1f}%) | "
                    f"Multi-Hazard Events: {multi_hazard_count:,} ({multi_hazard_count/total_records*100:.1f}%)")
    fig.text(0.5, 0.01, summary_text, ha='center', fontsize=9.5, style='italic', color='#555555',
             bbox=dict(boxstyle='round,pad=0.5', facecolor='#F5F5F5', edgecolor='#D0D0D0', alpha=0.8))
    
    plt.tight_layout(rect=[0, 0.05, 1, 1])
    out_path = os.path.join(OUTPUT_DIR, 'fig3_class_distribution.png')
    plt.savefig(out_path, dpi=300)
    plt.close()
    print(f"Saved: {out_path}")
    return out_path


# ==========================================
# FIGURE 4: CLASSIFICATION METRICS
# ==========================================
def generate_fig4_classification_metrics():
    print("Generating Figure 4: Classification Metrics...")
    results_path = os.path.join(MODEL_DIR, 'model_comparison_results.json')
    with open(results_path, 'r') as f:
        benchmarks = json.load(f)
        
    models = list(benchmarks.keys())
    # Extract metrics
    metrics = {
        'Subset Accuracy': [benchmarks[m].get('subset_accuracy', 0.0) * 100 for m in models],
        'Macro Precision': [benchmarks[m].get('macro_precision', 0.0) * 100 for m in models],
        'Macro Recall': [benchmarks[m].get('macro_recall', 0.0) * 100 for m in models],
        'Macro F1-Score': [benchmarks[m].get('macro_f1', 0.0) * 100 for m in models]
    }
    
    fig, ax = plt.subplots(figsize=(12, 6.5), dpi=300)
    
    x = np.arange(len(models))
    width = 0.18
    offsets = [-1.5 * width, -0.5 * width, 0.5 * width, 1.5 * width]
    
    # Modern palette
    metric_colors = ['#3a86ff', '#8338ec', '#ff006e', '#06d6a0']
    
    for (metric_name, values), offset, color in zip(metrics.items(), offsets, metric_colors):
        bars = ax.bar(x + offset, values, width, label=metric_name, color=color, edgecolor='#222222', linewidth=0.8, alpha=0.9, zorder=3)
        # Add labels
        for bar, val in zip(bars, values):
            if val > 3:
                ax.annotate(f'{val:.1f}%',
                            xy=(bar.get_x() + bar.get_width() / 2, bar.get_height()),
                            xytext=(0, 4),
                            textcoords="offset points",
                            ha='center', va='bottom', fontsize=8, fontweight='bold', rotation=0)

    ax.set_title('Figure 4 — Comprehensive Classification Metrics Across Models', fontsize=14, fontweight='bold', pad=28)
    ax.set_xlabel('Model Architecture', fontsize=12, fontweight='bold', labelpad=10)
    ax.set_ylabel('Score (%)', fontsize=12, fontweight='bold', labelpad=10)
    ax.set_xticks(x)
    ax.set_xticklabels(models, fontsize=10.5, fontweight='bold')
    ax.set_ylim(0, 110)
    ax.grid(axis='y', linestyle='--', alpha=0.6, zorder=0)
    
    # Place legend cleanly at the top center with 4 columns
    ax.legend(loc='upper center', bbox_to_anchor=(0.5, 1.08), ncol=4, frameon=True, 
              facecolor='#FAFAFA', edgecolor='#D0D0D0', fontsize=10.5, framealpha=0.95)
    ax.spines['top'].set_visible(False)
    ax.spines['right'].set_visible(False)
    
    # Highlight Attention + GRU as deployed model
    labels = ax.get_xticklabels()
    labels[-1].set_color('#D90429')
    ax.set_xticklabels(labels)
    
    plt.tight_layout()
    out_path = os.path.join(OUTPUT_DIR, 'fig4_classification_metrics.png')
    plt.savefig(out_path, dpi=300)
    plt.close()
    print(f"Saved: {out_path}")
    return out_path


# ==========================================
# FIGURE 5: ROC CURVES
# ==========================================
def generate_fig5_roc_curves():
    print("Generating Figure 5: ROC Curves...")
    
    # Prepare test data exactly as during model evaluation
    data_dict = prepare_spatiotemporal_data(
        csv_path=DATASET_PATH,
        seq_len=7,
        horizon=1,
        train_ratio=0.70,
        val_ratio=0.15
    )
    
    X_test_seq, X_test_stat, y_true = data_dict['test']
    
    # Load trained Attention + GRU Model
    model = AttentionGRUDisasterModel(
        temporal_dim=len(DYNAMIC_FEATURES),
        static_dim=len(STATIC_FEATURES),
        num_classes=len(DISASTERS),
        hidden_size=64
    )
    
    weights_path = os.path.join(MODEL_DIR, 'attention_plus_gru_weights.pt')
    if not os.path.exists(weights_path):
        weights_path = os.path.join(MODEL_DIR, 'attention_spatiotemporal_model.pt')
        
    model.load_state_dict(torch.load(weights_path, map_location=torch.device('cpu')))
    model.eval()
    
    with torch.no_grad():
        x_s = torch.tensor(X_test_seq, dtype=torch.float32)
        x_st = torch.tensor(X_test_stat, dtype=torch.float32)
        logits, _ = model(x_s, x_st)
        y_prob = torch.sigmoid(logits).numpy()
    
    fig, ax = plt.subplots(figsize=(9, 7.2), dpi=300)
    
    # Plot chance line
    ax.plot([0, 1], [0, 1], color='#7f8c8d', linestyle='--', linewidth=1.5, label='Chance (AUC = 0.500)', zorder=2)
    
    auc_scores = {}
    for idx, disaster in enumerate(DISASTERS):
        fpr, tpr, _ = roc_curve(y_true[:, idx], y_prob[:, idx])
        roc_auc = auc(fpr, tpr)
        auc_scores[disaster] = roc_auc
        
        ax.plot(
            fpr, tpr,
            color=COLORS[disaster],
            linewidth=2.6,
            label=f"{DISASTER_NAMES[disaster]} (AUC = {roc_auc:.3f})",
            zorder=4
        )
        
    # Micro-average ROC
    micro_fpr, micro_tpr, _ = roc_curve(y_true.ravel(), y_prob.ravel())
    micro_auc = auc(micro_fpr, micro_tpr)
    ax.plot(
        micro_fpr, micro_tpr,
        color='#1a1a1a',
        linestyle=':',
        linewidth=2.4,
        label=f"Micro-Average (AUC = {micro_auc:.3f})",
        zorder=5
    )
    
    ax.set_title('Figure 5 — Receiver Operating Characteristic (ROC) Curves per Hazard', fontsize=14, fontweight='bold', pad=15)
    ax.set_xlabel('False Positive Rate (1 - Specificity)', fontsize=12, fontweight='bold', labelpad=10)
    ax.set_ylabel('True Positive Rate (Sensitivity / Recall)', fontsize=12, fontweight='bold', labelpad=10)
    
    ax.set_xlim([-0.02, 1.02])
    ax.set_ylim([-0.02, 1.05])
    ax.grid(True, linestyle='--', alpha=0.6, zorder=0)
    
    ax.legend(loc='lower right', frameon=True, facecolor='white', edgecolor='#D0D0D0', fontsize=11, shadow=True)
    ax.spines['top'].set_visible(False)
    ax.spines['right'].set_visible(False)
    
    plt.tight_layout()
    out_path = os.path.join(OUTPUT_DIR, 'fig5_roc_curves.png')
    plt.savefig(out_path, dpi=300)
    plt.close()
    print(f"Saved: {out_path}")
    print("ROC AUCs:", {DISASTER_NAMES[k]: round(v, 4) for k, v in auc_scores.items()}, f"Micro AUC: {micro_auc:.4f}")
    return out_path

if __name__ == '__main__':
    generate_fig3_class_distribution()
    generate_fig4_classification_metrics()
    generate_fig5_roc_curves()
    print("\nAll 3 project figures generated successfully!")
