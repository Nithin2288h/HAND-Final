import json

with open('models/final_model_config.json') as f:
    config = json.load(f)

exp = config['comparison_experiment_details']
print("=== THRESHOLDS SELECTED ON VALIDATION SET ===")
for m_name in ['Standard LSTM', 'Standard GRU', 'Attention + GRU']:
    print(f"\n{m_name}:")
    for d, th in exp[m_name]['calibrated_thresholds'].items():
        val_m = exp[m_name]['validation_tuning_details'][d]['val_metrics']
        print(f"  - {d.upper():<10}: Threshold={th:.2f} | Val F1={val_m['f1']:.4f} (Prec={val_m['precision']:.4f}, Rec={val_m['recall']:.4f})")

print("\n=== TEST SET CONFUSION MATRIX & FALSE POSITIVES / NEGATIVES (CALIBRATED) ===")
for m_name in ['Standard LSTM', 'Standard GRU', 'Attention + GRU']:
    print(f"\n{m_name} (Calibrated on Test):")
    res = exp[m_name]['test_evaluation_calibrated']['per_class']
    for d in ['flood', 'cyclone', 'fire', 'landslide', 'drought']:
        c = res[d]
        print(f"  - {d.upper():<10}: Th={c['threshold_used']:.2f} | TP={c['tp']}, FP={c['fp']}, FN={c['fn']}, TN={c['tn']} | Prec={c['precision']:.4f}, Rec={c['recall']:.4f}, F1={c['f1_score']:.4f}")
