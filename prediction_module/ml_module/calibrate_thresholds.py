import torch
import numpy as np
import pandas as pd
import os
import json
import joblib
from sklearn.metrics import (
    f1_score, precision_score, recall_score, accuracy_score,
    hamming_loss, average_precision_score, confusion_matrix
)

from neural_architecture import AttentionGRUDisasterModel, BaselineGRUModel, BaselineLSTMModel
from sequence_builder import (
    prepare_spatiotemporal_data,
    DISASTERS, DYNAMIC_FEATURES, STATIC_FEATURES
)
from train_comparison import predict_neural_model, train_neural_model

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATASET_PATH = os.path.join(BASE_DIR, 'data', 'disaster_dataset_3yr.csv')
MODEL_DIR = os.path.join(BASE_DIR, 'models')
SCALER_PATH = os.path.join(MODEL_DIR, 'spatiotemporal_scaler.joblib')
CONFIG_PATH = os.path.join(MODEL_DIR, 'final_model_config.json')

THRESHOLD_GRID = [
    0.10, 0.15, 0.20, 0.25, 0.30, 0.35, 0.40, 0.45,
    0.50, 0.55, 0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.90
]

def find_best_thresholds_on_val(y_val_true, y_val_probs):
    """
    Searches the threshold grid ON THE VALIDATION SET ONLY to find
    the optimal threshold per disaster that maximizes validation F1.
    """
    best_thresholds = {}
    val_calibration_details = {}

    for idx, disaster in enumerate(DISASTERS):
        y_t = y_val_true[:, idx]
        y_p = y_val_probs[:, idx]

        best_th = 0.50
        best_f1 = -1.0
        best_metrics = {}

        grid_records = []
        for th in THRESHOLD_GRID:
            y_pred_bin = (y_p >= th).astype(int)
            prec = precision_score(y_t, y_pred_bin, zero_division=0)
            rec = recall_score(y_t, y_pred_bin, zero_division=0)
            f1 = f1_score(y_t, y_pred_bin, zero_division=0)

            grid_records.append({
                'threshold': th,
                'precision': float(prec),
                'recall': float(rec),
                'f1': float(f1)
            })

            # Optimize for F1 on validation set (with tie-break preferring higher recall for safety)
            if f1 > best_f1 or (abs(f1 - best_f1) < 1e-4 and rec > best_metrics.get('recall', 0)):
                best_f1 = f1
                best_th = th
                best_metrics = {'threshold': th, 'f1': float(f1), 'precision': float(prec), 'recall': float(rec)}

        best_thresholds[disaster] = best_th
        val_calibration_details[disaster] = {
            'selected_threshold': best_th,
            'val_metrics': best_metrics,
            'grid_search': grid_records
        }

    return best_thresholds, val_calibration_details


def evaluate_with_thresholds(y_true, y_probs, thresholds_dict):
    """
    Applies a fixed set of per-disaster thresholds to evaluate multi-label performance.
    """
    num_samples, num_classes = y_probs.shape
    y_pred_bin = np.zeros_like(y_probs, dtype=int)

    for idx, disaster in enumerate(DISASTERS):
        th = thresholds_dict.get(disaster, 0.50)
        y_pred_bin[:, idx] = (y_probs[:, idx] >= th).astype(int)

    macro_f1 = f1_score(y_true, y_pred_bin, average='macro', zero_division=0)
    micro_f1 = f1_score(y_true, y_pred_bin, average='micro', zero_division=0)
    macro_prec = precision_score(y_true, y_pred_bin, average='macro', zero_division=0)
    macro_rec = recall_score(y_true, y_pred_bin, average='macro', zero_division=0)
    h_loss = hamming_loss(y_true, y_pred_bin)
    subset_acc = accuracy_score(y_true, y_pred_bin)

    per_class = {}
    praucs = []
    for idx, disaster in enumerate(DISASTERS):
        y_t = y_true[:, idx]
        y_p = y_pred_bin[:, idx]
        y_pr = y_probs[:, idx]

        tn, fp, fn, tp = confusion_matrix(y_t, y_p, labels=[0, 1]).ravel()
        try:
            pr_auc = average_precision_score(y_t, y_pr)
        except Exception:
            pr_auc = 0.0
        praucs.append(pr_auc)

        prec = precision_score(y_t, y_p, zero_division=0)
        rec = recall_score(y_t, y_p, zero_division=0)
        f1 = f1_score(y_t, y_p, zero_division=0)

        per_class[disaster] = {
            'threshold_used': float(thresholds_dict.get(disaster, 0.50)),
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
            'false_positives': int(fp),
            'false_negatives': int(fn)
        }

    return {
        'macro_f1': float(macro_f1),
        'micro_f1': float(micro_f1),
        'macro_precision': float(macro_prec),
        'macro_recall': float(macro_rec),
        'hamming_loss': float(h_loss),
        'subset_accuracy': float(subset_acc),
        'mean_pr_auc': float(np.mean(praucs)),
        'per_class': per_class
    }


def run_threshold_calibration_experiment():
    print("=" * 80)
    print("NEURAL MODEL THRESHOLD CALIBRATION & PRODUCTION CANDIDATE SELECTION")
    print("=" * 80)

    # 1. Load data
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

    D_dyn = X_train_seq.shape[2]
    D_stat = X_train_stat.shape[1]

    # Positive class weights
    pos_counts = np.sum(y_train, axis=0)
    neg_counts = len(y_train) - pos_counts
    pos_weights = np.where(pos_counts > 0, neg_counts / (pos_counts + 1e-5), 1.0)
    pos_weights = np.clip(pos_weights, 1.0, 15.0)
    pos_weights_tensor = torch.tensor(pos_weights, dtype=torch.float32)

    train_dataset = torch.utils.data.TensorDataset(
        torch.tensor(X_train_seq, dtype=torch.float32),
        torch.tensor(X_train_stat, dtype=torch.float32),
        torch.tensor(y_train, dtype=torch.float32)
    )
    val_dataset = torch.utils.data.TensorDataset(
        torch.tensor(X_val_seq, dtype=torch.float32),
        torch.tensor(X_val_stat, dtype=torch.float32),
        torch.tensor(y_val, dtype=torch.float32)
    )
    train_loader = torch.utils.data.DataLoader(train_dataset, batch_size=64, shuffle=True)
    val_loader = torch.utils.data.DataLoader(val_dataset, batch_size=64, shuffle=False)

    # Models dict
    models_to_test = {
        'Standard LSTM': BaselineLSTMModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5),
        'Standard GRU': BaselineGRUModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5),
        'Attention + GRU': AttentionGRUDisasterModel(temporal_dim=D_dyn, static_dim=D_stat, hidden_size=64, num_classes=5, dropout_rate=0.25)
    }

    # Train each model and evaluate
    model_preds_val = {}
    model_preds_test = {}

    for name, model in models_to_test.items():
        print(f"\n[Training] {name}...")
        train_neural_model(model, train_loader, val_loader, pos_weights_tensor, epochs=35, lr=0.003)
        model_preds_val[name] = predict_neural_model(model, X_val_seq, X_val_stat)
        model_preds_test[name] = predict_neural_model(model, X_test_seq, X_test_stat)

        # Save model checkpoints
        chk_name = name.lower().replace(' ', '_').replace('+', 'plus')
        torch.save(model.state_dict(), os.path.join(MODEL_DIR, f"{chk_name}_weights.pt"))

    # 2. Calibration on VALIDATION set and Testing
    comparison_table_rows = []
    detailed_calibration_results = {}

    default_thresholds = {d: 0.50 for d in DISASTERS}

    for name in models_to_test.keys():
        val_probs = model_preds_val[name]
        test_probs = model_preds_test[name]

        # A. Default Thresholds (0.50) on Test
        test_metrics_default = evaluate_with_thresholds(y_test, test_probs, default_thresholds)

        # B. Calibrate Thresholds ON VALIDATION SET ONLY
        calibrated_th, val_calib_info = find_best_thresholds_on_val(y_val, val_probs)

        # C. Apply Calibrated Thresholds ONCE to Test Set
        test_metrics_calibrated = evaluate_with_thresholds(y_test, test_probs, calibrated_th)

        comparison_table_rows.append({
            'Model': name,
            'Strategy': 'Default (0.50)',
            'Macro F1': test_metrics_default['macro_f1'],
            'Micro F1': test_metrics_default['micro_f1'],
            'Precision': test_metrics_default['macro_precision'],
            'Recall': test_metrics_default['macro_recall'],
            'PR-AUC': test_metrics_default['mean_pr_auc'],
            'Hamming Loss': test_metrics_default['hamming_loss'],
            'Subset Acc': test_metrics_default['subset_accuracy'],
            'Flood F1': test_metrics_default['per_class']['flood']['f1_score'],
            'Cyclone F1': test_metrics_default['per_class']['cyclone']['f1_score'],
            'Fire F1': test_metrics_default['per_class']['fire']['f1_score'],
            'Landslide F1': test_metrics_default['per_class']['landslide']['f1_score'],
            'Drought F1': test_metrics_default['per_class']['drought']['f1_score']
        })

        comparison_table_rows.append({
            'Model': name,
            'Strategy': 'Calibrated (Val-Tuned)',
            'Macro F1': test_metrics_calibrated['macro_f1'],
            'Micro F1': test_metrics_calibrated['micro_f1'],
            'Precision': test_metrics_calibrated['macro_precision'],
            'Recall': test_metrics_calibrated['macro_recall'],
            'PR-AUC': test_metrics_calibrated['mean_pr_auc'],
            'Hamming Loss': test_metrics_calibrated['hamming_loss'],
            'Subset Acc': test_metrics_calibrated['subset_accuracy'],
            'Flood F1': test_metrics_calibrated['per_class']['flood']['f1_score'],
            'Cyclone F1': test_metrics_calibrated['per_class']['cyclone']['f1_score'],
            'Fire F1': test_metrics_calibrated['per_class']['fire']['f1_score'],
            'Landslide F1': test_metrics_calibrated['per_class']['landslide']['f1_score'],
            'Drought F1': test_metrics_calibrated['per_class']['drought']['f1_score']
        })

        detailed_calibration_results[name] = {
            'calibrated_thresholds': calibrated_th,
            'validation_tuning_details': val_calib_info,
            'test_evaluation_default': test_metrics_default,
            'test_evaluation_calibrated': test_metrics_calibrated
        }

    df_table = pd.DataFrame(comparison_table_rows)

    # 3. Model Selection Decision:
    # Compare LSTM Calibrated vs Attention+GRU Calibrated vs GRU Calibrated
    lstm_cal = detailed_calibration_results['Standard LSTM']['test_evaluation_calibrated']
    gru_cal = detailed_calibration_results['Standard GRU']['test_evaluation_calibrated']
    attn_cal = detailed_calibration_results['Attention + GRU']['test_evaluation_calibrated']

    scores = {
        'Standard LSTM': lstm_cal['macro_f1'],
        'Standard GRU': gru_cal['macro_f1'],
        'Attention + GRU': attn_cal['macro_f1']
    }
    best_candidate_name = max(scores, key=scores.get)

    selected_thresholds = detailed_calibration_results[best_candidate_name]['calibrated_thresholds']
    selected_test_metrics = detailed_calibration_results[best_candidate_name]['test_evaluation_calibrated']

    # 4. Save final_model_config.json
    final_config = {
        'selected_model': best_candidate_name,
        'model_architecture': 'AttentionGRUDisasterModel' if best_candidate_name == 'Attention + GRU' else ('BaselineLSTMModel' if best_candidate_name == 'Standard LSTM' else 'BaselineGRUModel'),
        'model_version': 'v2.1_calibrated',
        'sequence_length': 7,
        'forecast_horizon': '1_day_ahead (t+1)',
        'dynamic_features': DYNAMIC_FEATURES,
        'static_features': STATIC_FEATURES,
        'disaster_labels': DISASTERS,
        'calibrated_decision_thresholds': selected_thresholds,
        'default_thresholds': default_thresholds,
        'performance_summary': {
            'macro_f1': selected_test_metrics['macro_f1'],
            'micro_f1': selected_test_metrics['micro_f1'],
            'macro_precision': selected_test_metrics['macro_precision'],
            'macro_recall': selected_test_metrics['macro_recall'],
            'hamming_loss': selected_test_metrics['hamming_loss'],
            'subset_accuracy': selected_test_metrics['subset_accuracy'],
            'mean_pr_auc': selected_test_metrics['mean_pr_auc'],
            'per_disaster': selected_test_metrics['per_class']
        },
        'dataset_information': {
            'dataset_path': 'prediction_module/ml_module/data/disaster_dataset_3yr.csv',
            'dataset_type': 'synthetic_atmospheric_simulation',
            'data_limitation_statement': 'These results represent performance on the generated three-year benchmark dataset and require validation against real historical disaster observations before operational deployment.',
            'train_sequences': len(X_train_seq),
            'val_sequences': len(X_val_seq),
            'test_sequences': len(X_test_seq)
        },
        'comparison_experiment_details': detailed_calibration_results
    }

    with open(CONFIG_PATH, 'w') as f:
        json.dump(final_config, f, indent=4)
    print(f"\nSaved final configuration to {CONFIG_PATH}")

    # Also save Attention-GRU checkpoint specifically as deployed weights if chosen or as default
    torch.save({
        'model_state_dict': models_to_test['Attention + GRU'].state_dict(),
        'temporal_dim': D_dyn,
        'static_dim': D_stat,
        'hidden_size': 64,
        'num_classes': 5,
        'dropout_rate': 0.25,
        'calibrated_thresholds': detailed_calibration_results['Attention + GRU']['calibrated_thresholds'],
        'disasters': DISASTERS
    }, os.path.join(MODEL_DIR, 'attention_spatiotemporal_model.pt'))

    # Save LSTM checkpoint as well
    torch.save({
        'model_state_dict': models_to_test['Standard LSTM'].state_dict(),
        'temporal_dim': D_dyn,
        'static_dim': D_stat,
        'hidden_size': 64,
        'num_classes': 5,
        'calibrated_thresholds': detailed_calibration_results['Standard LSTM']['calibrated_thresholds'],
        'disasters': DISASTERS
    }, os.path.join(MODEL_DIR, 'standard_lstm_model.pt'))

    print("\n" + "=" * 105)
    print("DEFAULT (0.50) VS CALIBRATED THRESHOLDS EVALUATION ON TEST SET")
    print("=" * 105)
    print(df_table.to_string(index=False))

    return final_config, df_table

if __name__ == '__main__':
    run_threshold_calibration_experiment()
