import torch
import torch.nn as nn
import torch.optim as optim
from torch.utils.data import DataLoader
import numpy as np
import pandas as pd
from sklearn.multioutput import MultiOutputClassifier
from sklearn.ensemble import RandomForestClassifier, GradientBoostingClassifier
from xgboost import XGBClassifier
from sklearn.metrics import (
    f1_score, precision_score, recall_score, accuracy_score,
    hamming_loss, average_precision_score, confusion_matrix
)
import os
import json
import time
import joblib

from neural_architecture import AttentionGRUDisasterModel, BaselineGRUModel, BaselineLSTMModel
from sequence_builder import (
    prepare_spatiotemporal_data, SpatiotemporalDataset,
    DISASTERS, DYNAMIC_FEATURES, STATIC_FEATURES
)

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATASET_PATH = os.path.join(BASE_DIR, 'data', 'disaster_dataset_3yr.csv')
MODEL_DIR = os.path.join(BASE_DIR, 'models')
SCALER_PATH = os.path.join(MODEL_DIR, 'spatiotemporal_scaler.joblib')
METADATA_PATH = os.path.join(MODEL_DIR, 'model_metadata.json')
ATTN_MODEL_PATH = os.path.join(MODEL_DIR, 'attention_spatiotemporal_model.pt')

def evaluate_multilabel_predictions(y_true, y_pred_prob, threshold=0.5):
    """
    Computes rigorous multi-label and per-class evaluation metrics.
    """
    y_pred_bin = (y_pred_prob >= threshold).astype(int)
    
    macro_f1 = f1_score(y_true, y_pred_bin, average='macro', zero_division=0)
    micro_f1 = f1_score(y_true, y_pred_bin, average='micro', zero_division=0)
    macro_prec = precision_score(y_true, y_pred_bin, average='macro', zero_division=0)
    macro_rec = recall_score(y_true, y_pred_bin, average='macro', zero_division=0)
    h_loss = hamming_loss(y_true, y_pred_bin)
    subset_acc = accuracy_score(y_true, y_pred_bin)

    per_class = {}
    for idx, disaster in enumerate(DISASTERS):
        y_t = y_true[:, idx]
        y_p = y_pred_bin[:, idx]
        y_prob = y_pred_prob[:, idx]

        tn, fp, fn, tp = confusion_matrix(y_t, y_p, labels=[0, 1]).ravel()
        try:
            pr_auc = average_precision_score(y_t, y_prob)
        except Exception:
            pr_auc = 0.0

        prec = precision_score(y_t, y_p, zero_division=0)
        rec = recall_score(y_t, y_p, zero_division=0)
        f1 = f1_score(y_t, y_p, zero_division=0)

        per_class[disaster] = {
            'precision': float(prec),
            'recall': float(rec),
            'f1_score': float(f1),
            'pr_auc': float(pr_auc) if not np.isnan(pr_auc) else 0.0,
            'positives': int(np.sum(y_t == 1)),
            'negatives': int(np.sum(y_t == 0)),
            'tp': int(tp),
            'fp': int(fp),
            'fn': int(fn),
            'tn': int(tn),
            'false_negatives': int(fn)
        }

    return {
        'macro_f1': float(macro_f1),
        'micro_f1': float(micro_f1),
        'macro_precision': float(macro_prec),
        'macro_recall': float(macro_rec),
        'hamming_loss': float(h_loss),
        'subset_accuracy': float(subset_acc),
        'per_class': per_class
    }


def train_neural_model(model, train_loader, val_loader, pos_weights_tensor, epochs=35, lr=0.003):
    criterion = nn.BCEWithLogitsLoss(pos_weight=pos_weights_tensor)
    optimizer = optim.AdamW(model.parameters(), lr=lr, weight_decay=1e-4)
    scheduler = optim.lr_scheduler.ReduceLROnPlateau(optimizer, mode='min', factor=0.5, patience=4)

    best_val_loss = float('inf')
    best_weights = None

    for epoch in range(1, epochs + 1):
        model.train()
        train_loss = 0.0
        for x_seq, x_stat, y in train_loader:
            optimizer.zero_grad()
            logits, _ = model(x_seq, x_stat)
            loss = criterion(logits, y)
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), max_norm=1.0)
            optimizer.step()
            train_loss += loss.item() * len(y)

        train_loss /= len(train_loader.dataset)

        # Validation
        model.eval()
        val_loss = 0.0
        with torch.no_grad():
            for x_seq, x_stat, y in val_loader:
                logits, _ = model(x_seq, x_stat)
                loss = criterion(logits, y)
                val_loss += loss.item() * len(y)

        val_loss /= len(val_loader.dataset)
        scheduler.step(val_loss)

        if val_loss < best_val_loss:
            best_val_loss = val_loss
            best_weights = {k: v.cpu().clone() for k, v in model.state_dict().items()}

    if best_weights:
        model.load_state_dict(best_weights)
    return model


def predict_neural_model(model, X_seq, X_stat):
    model.eval()
    with torch.no_grad():
        x_s = torch.tensor(X_seq, dtype=torch.float32)
        x_st = torch.tensor(X_stat, dtype=torch.float32)
        logits, _ = model(x_s, x_st)
        probs = torch.sigmoid(logits).numpy()
    return probs


def train_and_compare_all():
    print("=" * 80)
    print("RELIEFSYNC PRO: SPATIOTEMPORAL MULTI-LABEL DISASTER MODEL TRAINING & BENCHMARK")
    print("=" * 80)

    os.makedirs(MODEL_DIR, exist_ok=True)

    # 1. Prepare data with chronological splitting
    print("\n[Step 1] Loading and Chronologically Splitting Dataset (70% Train, 15% Val, 15% Test)...")
    data_dict = prepare_spatiotemporal_data(
        csv_path=DATASET_PATH,
        seq_len=7,
        horizon=1,
        train_ratio=0.70,
        val_ratio=0.15,
        scaler_save_path=SCALER_PATH
    )

    X_train_seq, X_train_stat, y_train = data_dict['train']
    X_val_seq, X_val_stat, y_val = data_dict['val']
    X_test_seq, X_test_stat, y_test = data_dict['test']

    print(f"  Train sequences: {X_train_seq.shape[0]} | Val sequences: {X_val_seq.shape[0]} | Test sequences: {X_test_seq.shape[0]}")
    print(f"  Temporal feature shape per sample: {X_train_seq.shape[1:]} | Static shape: {X_train_stat.shape[1:]}")

    # Calculate positive class weights for BCE loss
    pos_counts = np.sum(y_train, axis=0)
    neg_counts = len(y_train) - pos_counts
    pos_weights = np.where(pos_counts > 0, neg_counts / (pos_counts + 1e-5), 1.0)
    # Clip weights to avoid extreme gradient explosion
    pos_weights = np.clip(pos_weights, 1.0, 15.0)
    pos_weights_tensor = torch.tensor(pos_weights, dtype=torch.float32)

    print("\n  Positive class weights (for imbalanced multi-label learning):")
    for d, w, p in zip(DISASTERS, pos_weights, pos_counts):
        print(f"    - {d.upper():<10}: {w:.2f} (Positives in train: {int(p)})")

    # Flatten sequences for tree-based tabular baselines (7*13 + 4 = 95 features)
    N_tr, S, D_dyn = X_train_seq.shape
    D_stat = X_train_stat.shape[1]

    X_train_flat = np.hstack([X_train_seq.reshape(N_tr, -1), X_train_stat])
    X_val_flat = np.hstack([X_val_seq.reshape(len(X_val_seq), -1), X_val_stat])
    X_test_flat = np.hstack([X_test_seq.reshape(len(X_test_seq), -1), X_test_stat])

    # PyTorch DataLoaders
    train_dataset = SpatiotemporalDataset(X_train_seq, X_train_stat, y_train)
    val_dataset = SpatiotemporalDataset(X_val_seq, X_val_stat, y_val)
    train_loader = DataLoader(train_dataset, batch_size=64, shuffle=True)
    val_loader = DataLoader(val_dataset, batch_size=64, shuffle=False)

    results = {}
    baseline_models_dict = {}

    # -------------------------------------------------------------
    # Model 1: Random Forest Baseline
    # -------------------------------------------------------------
    print("\n[Step 2] Training Random Forest Baseline (Multi-Output)...")
    rf = MultiOutputClassifier(RandomForestClassifier(n_estimators=100, random_state=42, n_jobs=-1))
    rf.fit(X_train_flat, y_train)
    rf_probs_list = rf.predict_proba(X_test_flat) # list of (N, 2) arrays
    rf_probs = np.column_stack([p[:, 1] if p.shape[1] > 1 else np.zeros(len(p)) for p in rf_probs_list])
    results['Random Forest'] = evaluate_multilabel_predictions(y_test, rf_probs)
    baseline_models_dict['Random Forest'] = rf
    print(f"  -> Random Forest: Macro F1={results['Random Forest']['macro_f1']:.4f}, Hamming Loss={results['Random Forest']['hamming_loss']:.4f}")

    # -------------------------------------------------------------
    # Model 2: Gradient Boosting Baseline
    # -------------------------------------------------------------
    print("\n[Step 3] Training Gradient Boosting Baseline (Multi-Output)...")
    gb = MultiOutputClassifier(GradientBoostingClassifier(n_estimators=100, random_state=42))
    gb.fit(X_train_flat, y_train)
    gb_probs_list = gb.predict_proba(X_test_flat)
    gb_probs = np.column_stack([p[:, 1] if p.shape[1] > 1 else np.zeros(len(p)) for p in gb_probs_list])
    results['Gradient Boosting'] = evaluate_multilabel_predictions(y_test, gb_probs)
    baseline_models_dict['Gradient Boosting'] = gb
    print(f"  -> Gradient Boosting: Macro F1={results['Gradient Boosting']['macro_f1']:.4f}, Hamming Loss={results['Gradient Boosting']['hamming_loss']:.4f}")

    # -------------------------------------------------------------
    # Model 3: XGBoost Baseline
    # -------------------------------------------------------------
    print("\n[Step 4] Training XGBoost Baseline (Multi-Output)...")
    xgb = MultiOutputClassifier(XGBClassifier(n_estimators=100, random_state=42, eval_metric='logloss'))
    xgb.fit(X_train_flat, y_train)
    xgb_probs_list = xgb.predict_proba(X_test_flat)
    xgb_probs = np.column_stack([p[:, 1] if p.shape[1] > 1 else np.zeros(len(p)) for p in xgb_probs_list])
    results['XGBoost'] = evaluate_multilabel_predictions(y_test, xgb_probs)
    baseline_models_dict['XGBoost'] = xgb
    print(f"  -> XGBoost: Macro F1={results['XGBoost']['macro_f1']:.4f}, Hamming Loss={results['XGBoost']['hamming_loss']:.4f}")

    # -------------------------------------------------------------
    # Model 4: Standard LSTM Baseline
    # -------------------------------------------------------------
    print("\n[Step 5] Training Standard LSTM Baseline (Multi-Label)...")
    lstm_model = BaselineLSTMModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5)
    train_neural_model(lstm_model, train_loader, val_loader, pos_weights_tensor, epochs=30, lr=0.003)
    lstm_probs = predict_neural_model(lstm_model, X_test_seq, X_test_stat)
    results['Standard LSTM'] = evaluate_multilabel_predictions(y_test, lstm_probs)
    print(f"  -> Standard LSTM: Macro F1={results['Standard LSTM']['macro_f1']:.4f}, Hamming Loss={results['Standard LSTM']['hamming_loss']:.4f}")

    # -------------------------------------------------------------
    # Model 5: Standard GRU Baseline
    # -------------------------------------------------------------
    print("\n[Step 6] Training Standard GRU Baseline (Multi-Label)...")
    gru_model = BaselineGRUModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5)
    train_neural_model(gru_model, train_loader, val_loader, pos_weights_tensor, epochs=30, lr=0.003)
    gru_probs = predict_neural_model(gru_model, X_test_seq, X_test_stat)
    results['Standard GRU'] = evaluate_multilabel_predictions(y_test, gru_probs)
    print(f"  -> Standard GRU: Macro F1={results['Standard GRU']['macro_f1']:.4f}, Hamming Loss={results['Standard GRU']['hamming_loss']:.4f}")

    # -------------------------------------------------------------
    # Model 6: Proposed Attention + GRU Model
    # -------------------------------------------------------------
    print("\n[Step 7] Training Proposed Attention-based GRU Spatiotemporal Model...")
    attn_gru_model = AttentionGRUDisasterModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5, dropout_rate=0.25)
    train_neural_model(attn_gru_model, train_loader, val_loader, pos_weights_tensor, epochs=35, lr=0.003)
    attn_gru_probs = predict_neural_model(attn_gru_model, X_test_seq, X_test_stat)
    results['Attention + GRU'] = evaluate_multilabel_predictions(y_test, attn_gru_probs)
    print(f"  -> Attention + GRU: Macro F1={results['Attention + GRU']['macro_f1']:.4f}, Hamming Loss={results['Attention + GRU']['hamming_loss']:.4f}")

    # Save Best Attention-GRU Model Weights
    torch.save({
        'model_state_dict': attn_gru_model.state_dict(),
        'temporal_dim': D_dyn,
        'static_dim': D_stat,
        'hidden_size': 64,
        'num_classes': 5,
        'dropout_rate': 0.25,
        'disasters': DISASTERS
    }, ATTN_MODEL_PATH)
    print(f"\nSaved Attention-GRU Model to {ATTN_MODEL_PATH}")

    # Save Baseline Models
    joblib.dump(baseline_models_dict, os.path.join(MODEL_DIR, 'baseline_models.joblib'))

    # Save Metadata & Comparison Report
    metadata = {
        'model_name': 'attention_gru_multilabel',
        'model_version': 'v2_spatiotemporal',
        'training_timestamp': time.strftime('%Y-%m-%d %H:%M:%S'),
        'dataset_info': {
            'dataset_name': 'disaster_dataset_3yr.csv',
            'dataset_type': 'synthetic_atmospheric_simulation',
            'notes': 'Trained on 3-year simulated meteorological benchmark data. Not real-world observational data.',
            'total_sequences': len(X_train_seq) + len(X_val_seq) + len(X_test_seq),
            'train_sequences': len(X_train_seq),
            'val_sequences': len(X_val_seq),
            'test_sequences': len(X_test_seq),
            'sequence_length': 7,
            'forecast_horizon': '1_day_ahead (t+1)'
        },
        'dynamic_features': DYNAMIC_FEATURES,
        'static_features': STATIC_FEATURES,
        'disaster_labels': DISASTERS,
        'risk_thresholds': {
            'low': [0.0, 0.30],
            'moderate': [0.30, 0.60],
            'high': [0.60, 0.80],
            'critical': [0.80, 1.0]
        },
        'model_comparison_benchmark': results,
        'deployed_model': {
            'architecture': 'AttentionGRUDisasterModel',
            'macro_f1': results['Attention + GRU']['macro_f1'],
            'macro_recall': results['Attention + GRU']['macro_recall'],
            'macro_precision': results['Attention + GRU']['macro_precision'],
            'hamming_loss': results['Attention + GRU']['hamming_loss'],
            'subset_accuracy': results['Attention + GRU']['subset_accuracy'],
            'per_class_metrics': results['Attention + GRU']['per_class']
        }
    }

    with open(METADATA_PATH, 'w') as f:
        json.dump(metadata, f, indent=4)
    print(f"Saved Metadata & Comparison Report to {METADATA_PATH}")

    # Print Formatted Markdown Comparison Table
    print("\n" + "=" * 95)
    print("MODEL COMPARISON REPORT (Test Set Evaluation - Unseen Time Horizon)")
    print("=" * 95)
    print(f"{'Model':<22} | {'Macro F1':<10} | {'Recall':<10} | {'Precision':<10} | {'Hamming Loss':<14} | {'Subset Acc':<10}")
    print("-" * 95)
    for model_name, m in results.items():
        print(f"{model_name:<22} | {m['macro_f1']:<10.4f} | {m['macro_recall']:<10.4f} | {m['macro_precision']:<10.4f} | {m['hamming_loss']:<14.4f} | {m['subset_accuracy']:<10.4f}")
    print("=" * 95)

    print("\nPER-DISASTER METRICS (Attention + GRU):")
    print(f"{'Disaster':<12} | {'F1-Score':<10} | {'Recall':<10} | {'Precision':<10} | {'PR-AUC':<10} | {'False Negatives':<15}")
    print("-" * 75)
    for d in DISASTERS:
        cm = results['Attention + GRU']['per_class'][d]
        print(f"{d.upper():<12} | {cm['f1_score']:<10.4f} | {cm['recall']:<10.4f} | {cm['precision']:<10.4f} | {cm['pr_auc']:<10.4f} | {cm['false_negatives']:<15}")

    return metadata

if __name__ == '__main__':
    train_and_compare_all()
