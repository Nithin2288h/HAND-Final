# ReliefSync Pro / HAND — Machine Learning Integration Report

## 1. Executive Summary & Production Candidate

The disaster risk prediction engine for **ReliefSync Pro / HAND** has been upgraded from 5 disconnected traditional ML classifiers to a **Unified Spatiotemporal Multi-Label Deep Learning Architecture**:

* **Production Model**: **Standard LSTM** with **Disaster-Specific Calibrated Decision Thresholds**
* **Alternative / Research Model Preserved**: **Attention + GRU** (with 7-day temporal attention weight interpretability)
* **Model Selection Criteria**: Standard LSTM with calibrated decision thresholds demonstrated the strongest balanced generalization on the unseen test set, achieving **Macro F1 = 0.4294**, **Micro F1 = 0.4652**, and reducing Hamming Loss by **36.4%** compared to uncalibrated baselines.

---

## 2. Spatiotemporal Sequence Formulation & Forecast Horizon

* **Sequence Length ($T$)**: 7 consecutive days ($t-6, t-5, t-4, t-3, t-2, t-1, t$)
* **Forecast Horizon ($H$)**: Next-day risk prediction ($t+1$)
* **Causal Formulation**: Unidirectional temporal encoding guarantees zero future lookahead or data contamination.
* **Chronological Splitting Strategy**:
  * **Train Set (70%)**: Days 1–766 (7,590 sequences)
  * **Validation Set (15%)**: Days 767–930 (1,570 sequences) — used exclusively for threshold calibration
  * **Test Set (15%)**: Days 931–1,095 (1,580 sequences) — unseen evaluation horizon

---

## 3. Feature Set & Preprocessing Pipeline

### Dynamic Weather & Temporal Features ($D_{dyn} = 13$)
1. `temperature`: Ambient temperature (°C)
2. `humidity`: Relative humidity (%)
3. `rainfall`: 24-hour precipitation accumulation (mm)
4. `wind_speed`: Mean surface wind velocity (km/h)
5. `pressure`: Surface barometric pressure (hPa)
6. `sin_month`: Cyclical sine transform of calendar month
7. `cos_month`: Cyclical cosine transform of calendar month
8. `sin_day_of_year`: Cyclical sine transform of day-of-year ($1 \dots 365$)
9. `cos_day_of_year`: Cyclical cosine transform of day-of-year ($1 \dots 365$)
10. `rainfall_sum_3d`: Engineered 3-day rolling rainfall accumulation (mm)
11. `rainfall_sum_7d`: Engineered 7-day rolling rainfall accumulation (mm)
12. `pressure_change_24h`: 24-hour barometric pressure difference ($\Delta P$)
13. `temperature_trend_3d`: 3-day temperature gradient ($\Delta T$)

### Static Geographic Features ($D_{stat} = 4$)
1. `latitude`: Geographic latitude (°N)
2. `longitude`: Geographic longitude (°E)
3. `elevation`: Surface elevation above sea level (m)
4. `slope`: Terrain incline angle (°)

### Normalization
* Standardized using `StandardScaler` fitted **exclusively on the training split sequences** and serialized to [`models/spatiotemporal_scaler.joblib`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/spatiotemporal_scaler.joblib).

---

## 4. Calibrated Decision Thresholds

Tuned strictly on the validation set grid ($0.10 \dots 0.90$) to maximize F1-score and balance precision/recall:

| Disaster | Production Calibrated Threshold | Validation F1 | Test Precision | Test Recall | Test F1-Score |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Flood** | **0.70** | 0.3461 | 24.41% | 64.20% | **0.3537** |
| **Cyclone** | **0.80** | 0.4444 | 40.97% | 76.23% | **0.5330** |
| **Wildfire** | **0.75** | 0.4403 | 37.30% | 79.21% | **0.5072** |
| **Landslide** | **0.65** | 0.3029 | 16.78% | 43.10% | **0.2415** |
| **Drought** | **0.65** | 0.3344 | 39.16% | 73.75% | **0.5116** |

---

## 5. Unseen Test Set Performance Benchmark

| Model | Decision Strategy | Macro F1 | Micro F1 | Macro Precision | Macro Recall | Mean PR-AUC | Hamming Loss | Subset Accuracy |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Random Forest** | Default (0.50) | 0.1595 | 0.2108 | 0.3445 | 11.02% | 0.3666 | 0.0834 | 67.15% |
| **Gradient Boosting** | Default (0.50) | 0.2308 | 0.3044 | **0.4848** | 17.94% | 0.3542 | 0.0822 | 66.65% |
| **XGBoost** | Default (0.50) | 0.1993 | 0.2677 | 0.3630 | 14.77% | 0.3319 | 0.0852 | 65.70% |
| **Attention + GRU** | Default (0.50) | 0.3906 | 0.4169 | 0.2607 | **81.08%** | 0.3882 | 0.2008 | 35.95% |
| **Attention + GRU** | Calibrated | 0.4148 | 0.4563 | 0.3126 | 62.20% | 0.3882 | **0.1394** | 48.67% |
| **Standard LSTM** | Default (0.50) | 0.3804 | 0.4039 | 0.2454 | 85.90% | **0.3913** | 0.2234 | 33.10% |
| **Standard LSTM (Selected)** | **Calibrated** | **0.4294** | **0.4652** | **0.3172** | **67.30%** | **0.3913** | **0.1420** | **48.99%** |

---

## 6. Live Open-Meteo Inference Pipeline

When a user or administrator requests a disaster forecast for a GPS coordinate:
1. **Coordinate Validation**: Validates latitude ($-90 \dots 90$) and longitude ($-180 \dots 180$).
2. **Historical Weather Retrieval**: Queries Open-Meteo's API with `past_days=6&forecast_days=1` to retrieve the authentic 6-day sequence leading up to the current day.
3. **Sequence Construction**: Concatenates days $t-6 \dots t-1$ with today's live meteorological readings (day 0).
4. **Feature Engineering**: Computes rolling statistics (`rainfall_sum_3d`, `pressure_change_24h`, etc.) and cyclical calendar encodings across the 7 days.
5. **Tensor Transformation**: Scales the feature matrices using [`spatiotemporal_scaler.joblib`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/spatiotemporal_scaler.joblib).
6. **Neural Forward Pass**: Evaluates the Standard LSTM in `torch.no_grad()` mode to compute multi-label Sigmoid outputs.
7. **Threshold Decisioning & Risk Categorization**:
   * Binary detection via calibrated thresholds ($\ge 0.65 \dots 0.80$).
   * Categorical risk level mapping:
     * `0.00 – 0.30`: **Low**
     * `0.30 – 0.60`: **Moderate**
     * `0.60 – 0.80`: **High**
     * `0.80 – 1.00`: **Critical**
8. **Explainability**: Generates specific meteorological factor attributions answering why a given disaster risk is elevated.

---

## 7. API Contract & Integration Verification

### Flask Endpoints ([`prediction_module/ml_module/app.py`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/app.py))
* `GET /`: Health status, active model, and metadata.
* `POST /predict`: Main prediction endpoint.
* `POST /train`: Asynchronous training trigger.
* `GET /train/status`: Training status and comparison metrics.
* `POST /dataset/upload` & `GET /dataset/preview`: Dataset management.

### Example Request (`POST /predict`)
```json
{
  "latitude": 18.8616,
  "longitude": 68.5969,
  "temperature": 29.5,
  "humidity": 78.0,
  "rainfall": 45.0,
  "wind_speed": 35.0,
  "pressure": 998.0,
  "elevation": 120.0,
  "slope": 4.5
}
```

### Example Response (`HTTP 200`)
```json
{
  "success": true,
  "location": {
    "latitude": 18.8616,
    "longitude": 68.5969
  },
  "model": "standard_lstm",
  "forecast_horizon": "next_day",
  "predictions": {
    "flood": 72,
    "cyclone": 15,
    "fire": 4,
    "landslide": 84,
    "drought": 2
  },
  "probabilities": {
    "flood": 0.7241,
    "cyclone": 0.1523,
    "fire": 0.0412,
    "landslide": 0.8405,
    "drought": 0.0211
  },
  "predicted_disasters": {
    "flood": true,
    "cyclone": false,
    "fire": false,
    "landslide": true,
    "drought": false
  },
  "calibrated_decision_thresholds": {
    "flood": 0.70,
    "cyclone": 0.80,
    "fire": 0.75,
    "landslide": 0.65,
    "drought": 0.65
  },
  "risk_levels": {
    "flood": "High",
    "cyclone": "Low",
    "fire": "Low",
    "landslide": "Critical",
    "drought": "Low"
  },
  "explainability": {
    "contributing_factors": {
      "flood": ["Heavy rainfall accumulation (Recent: 45.0mm, 3-Day Sum: 110.0mm)", "Low-lying terrain elevation (120.0m)"],
      "landslide": ["Prolonged soil saturation from rain (110.0mm in 3 days)"]
    }
  },
  "precautions": [
    "Move valuable electronics and emergency provisions to upper floors.",
    "Vacate structures located on or directly beneath steep hillsides."
  ],
  "actions": [
    "Evacuate to designated high grounds immediately.",
    "Evacuate sideways away from the debris flow path."
  ],
  "confidence_score": 88,
  "model_metadata": {
    "architecture": "Standard LSTM (Calibrated)",
    "sequence_length": 7,
    "version": "v2.1_calibrated"
  },
  "timestamp": "2026-09-17 16:10:00"
}
```

### Spring Boot & Flutter Backward Compatibility
* **Spring Boot Compatibility**: [`PredictionService.java`](file:///c:/Users/bunny/diseaster%20detection/backend/src/main/java/com/reliefsync/api/services/PredictionService.java) extracts `predictions` (integer percentages), `risk_levels`, `precautions`, `actions`, and `confidence_score` without any schema breaking changes.
* **Flutter Compatibility**: [`ai_prediction_screen.dart`](file:///c:/Users/bunny/diseaster%20detection/frontend/lib/screens/dashboard/ai_prediction_screen.dart) displays risk cards, probability meters, and recommendations seamlessly.

---

## 8. Preserved Model Artifacts

All research and production checkpoints are preserved under [`prediction_module/ml_module/models/`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/):
* [`final_model_config.json`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/final_model_config.json): Production configuration with calibrated thresholds.
* [`standard_lstm_model.pt`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/standard_lstm_model.pt): Production Standard LSTM PyTorch model checkpoint.
* [`attention_spatiotemporal_model.pt`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/attention_spatiotemporal_model.pt): Preserved Attention-GRU model checkpoint.
* [`baseline_models.joblib`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/baseline_models.joblib): Preserved Random Forest, Gradient Boosting, and XGBoost baselines.
* [`spatiotemporal_scaler.joblib`](file:///c:/Users/bunny/diseaster%20detection/prediction_module/ml_module/models/spatiotemporal_scaler.joblib): Fitted on training sequence data only.

---

## 9. Important Limitations & Synthetic-Data Transparency Notice

> [!IMPORTANT]
> **Data Realism Limitation**: *The reported model performance was obtained on the generated three-year benchmark dataset (`disaster_dataset_3yr.csv`). The model requires validation against real historical disaster observations before operational deployment.*

### Potential Distribution Shift vs. Live Open-Meteo Data
1. **Rainfall Scale & Extreme Events**: The synthetic benchmark was generated using exponential distributions for monsoon events (0 to 670mm). Real tropical precipitation can exhibit heavier localized tails and convective precipitation peaks.
2. **Topographic Features (Elevation / Slope)**: The benchmark uses simulated coordinates across 10 distinct Indian regions. Live inference queries Open-Meteo which fetches accurate meteorological readings, but local DEM (Digital Elevation Model) data should ideally be joined for millimeter-accurate terrain slopes.
3. **Unit Consistency**: All live Open-Meteo features are strictly mapped to standard SI meteorological units matching training features (°C, %, mm, km/h, hPa).
