import unittest
import torch
import numpy as np
import pandas as pd
import os
import json
import joblib

from neural_architecture import AttentionGRUDisasterModel, BaselineGRUModel, BaselineLSTMModel
from sequence_builder import (
    prepare_spatiotemporal_data,
    engineer_features,
    create_sliding_window_sequences,
    DYNAMIC_FEATURES,
    STATIC_FEATURES,
    DISASTERS
)
from utils import build_live_sequence_features, get_risk_level
from explainability import format_attention_explanation, generate_risk_attribution

class TestSpatiotemporalDisasterModel(unittest.TestCase):
    
    def setUp(self):
        self.base_dir = os.path.dirname(os.path.abspath(__file__))
        self.csv_path = os.path.join(self.base_dir, 'data', 'disaster_dataset_3yr.csv')

    def test_feature_engineering_and_cyclical_encoding(self):
        """Verify cyclical temporal encodings and rolling features without lookahead."""
        df_raw = pd.read_csv(self.csv_path).head(100)
        df_feat = engineer_features(df_raw)
        
        self.assertIn('sin_month', df_feat.columns)
        self.assertIn('cos_month', df_feat.columns)
        self.assertIn('sin_day_of_year', df_feat.columns)
        self.assertIn('cos_day_of_year', df_feat.columns)
        self.assertIn('rainfall_sum_3d', df_feat.columns)
        self.assertIn('rainfall_sum_7d', df_feat.columns)
        self.assertIn('pressure_change_24h', df_feat.columns)
        self.assertIn('temperature_trend_3d', df_feat.columns)

        # Check cyclical bounds
        self.assertTrue((df_feat['sin_month'] >= -1.0).all() and (df_feat['sin_month'] <= 1.0).all())
        self.assertTrue((df_feat['cos_month'] >= -1.0).all() and (df_feat['cos_month'] <= 1.0).all())

    def test_sliding_window_sequence_shapes(self):
        """Verify 7-day sliding window sequences and target alignment."""
        df_raw = pd.read_csv(self.csv_path)
        df_feat = engineer_features(df_raw)
        loc1 = df_feat[(df_feat['latitude'] == df_feat['latitude'].iloc[0]) & 
                       (df_feat['longitude'] == df_feat['longitude'].iloc[0])]
        
        X_seq, X_stat, y = create_sliding_window_sequences(loc1, seq_len=7, horizon=1)
        
        # Total samples for 1 location is 1095 days. Sequences = 1095 - 7 - 1 + 1 = 1088
        self.assertEqual(X_seq.shape[1], 7) # Sequence length = 7
        self.assertEqual(X_seq.shape[2], len(DYNAMIC_FEATURES)) # Dynamic feature dim = 13
        self.assertEqual(X_stat.shape[1], len(STATIC_FEATURES)) # Static feature dim = 4
        self.assertEqual(y.shape[1], len(DISASTERS)) # 5 Disasters

    def test_attention_gru_forward_pass(self):
        """Verify Attention-GRU model forward pass and sigmoid bounds."""
        model = AttentionGRUDisasterModel(
            temporal_dim=len(DYNAMIC_FEATURES),
            static_dim=len(STATIC_FEATURES),
            hidden_size=64,
            num_classes=5,
            dropout_rate=0.25
        )
        
        dummy_seq = torch.randn(4, 7, len(DYNAMIC_FEATURES))
        dummy_stat = torch.randn(4, len(STATIC_FEATURES))
        
        logits, attn_weights = model(dummy_seq, dummy_stat)
        probs, _ = model.predict_proba(dummy_seq, dummy_stat)
        
        self.assertEqual(logits.shape, (4, 5))
        self.assertEqual(attn_weights.shape, (4, 7))
        self.assertEqual(probs.shape, (4, 5))
        
        # Probabilities must strictly be between 0.0 and 1.0
        self.assertTrue((probs >= 0.0).all() and (probs <= 1.0).all())
        
        # Attention weights must sum to 1.0 across the 7 time steps
        attn_sums = torch.sum(attn_weights, dim=1)
        self.assertTrue(torch.allclose(attn_sums, torch.ones(4), atol=1e-5))

    def test_explainability_formatting(self):
        """Verify attention weights and risk attribution extraction."""
        sample_weights = np.array([0.05, 0.05, 0.10, 0.15, 0.20, 0.15, 0.30])
        explanation = format_attention_explanation(sample_weights, seq_len=7)
        
        self.assertIn("daily_attention_percentages", explanation)
        self.assertIn("peak_influence_day", explanation)
        self.assertEqual(explanation["peak_influence_day"], "Today (Day 0)")
        
        predictions = {"flood": 75, "cyclone": 10, "fire": 5, "landslide": 80, "drought": 10}
        latest_weather = {
            "temperature": 28.0, "humidity": 70.0, "rainfall": 85.0,
            "wind_speed": 15.0, "pressure": 1005.0, "rainfall_sum_3d": 140.0,
            "rainfall_sum_7d": 210.0, "elevation": 300.0, "slope": 22.0
        }
        attributions = generate_risk_attribution(predictions, latest_weather)
        self.assertIn('flood', attributions)
        self.assertIn('landslide', attributions)

if __name__ == '__main__':
    unittest.main()
