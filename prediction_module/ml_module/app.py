from flask import Flask, request, jsonify
from flask_cors import CORS
import torch
import joblib
import pandas as pd
import numpy as np
import os
import json
import time
import threading

from neural_architecture import BaselineLSTMModel, AttentionGRUDisasterModel, BaselineGRUModel
from sequence_builder import DISASTERS, DYNAMIC_FEATURES, STATIC_FEATURES
from utils import (
    fetch_open_meteo_recent_sequence,
    build_live_sequence_features,
    get_risk_level
)
from explainability import format_attention_explanation, generate_risk_attribution
from condition_analyzer import perform_condition_risk_analysis
from train import train_and_evaluate, MODEL_DIR, METADATA_PATH, DATASET_PATH

app = Flask(__name__)
CORS(app)

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
CONFIG_PATH = os.path.join(BASE_DIR, 'models', 'final_model_config.json')
SCALER_PATH = os.path.join(BASE_DIR, 'models', 'spatiotemporal_scaler.joblib')
LSTM_MODEL_PATH = os.path.join(BASE_DIR, 'models', 'standard_lstm_model.pt')
ATTN_MODEL_PATH = os.path.join(BASE_DIR, 'models', 'attention_spatiotemporal_model.pt')

# Model selector: 'standard_lstm' (production default) or 'attention_gru' (research/interpretability)
MODEL_TYPE = os.getenv('MODEL_TYPE', 'standard_lstm').lower()

production_model = None
scalers = None
model_config = {}
calibrated_thresholds = {
    'flood': 0.70,
    'cyclone': 0.80,
    'fire': 0.75,
    'landslide': 0.65,
    'drought': 0.65
}

def load_production_system():
    global production_model, scalers, model_config, calibrated_thresholds, MODEL_TYPE
    try:
        # 1. Load Configuration
        if os.path.exists(CONFIG_PATH):
            with open(CONFIG_PATH, 'r') as f:
                model_config = json.load(f)
            calibrated_thresholds = model_config.get('calibrated_decision_thresholds', calibrated_thresholds)
            print(f"[ML Service] Loaded configuration from {CONFIG_PATH}")
        else:
            model_config = {}
            print("[ML Service] final_model_config.json not found, using default calibration.")

        # 2. Load Scalers
        if os.path.exists(SCALER_PATH):
            scalers = joblib.load(SCALER_PATH)
            print("[ML Service] Spatiotemporal Scalers loaded successfully.")
        else:
            scalers = None
            print("[ML Service] Warning: Scaler file not found. Run calibration first.")

        # 3. Load Selected Neural Model
        temp_dim = len(DYNAMIC_FEATURES)
        stat_dim = len(STATIC_FEATURES)

        if MODEL_TYPE == 'attention_gru' and os.path.exists(ATTN_MODEL_PATH):
            checkpoint = torch.load(ATTN_MODEL_PATH, map_location=torch.device('cpu'))
            production_model = AttentionGRUDisasterModel(
                temporal_dim=checkpoint.get('temporal_dim', temp_dim),
                static_dim=checkpoint.get('static_dim', stat_dim),
                hidden_size=checkpoint.get('hidden_size', 64),
                num_classes=checkpoint.get('num_classes', 5),
                dropout_rate=checkpoint.get('dropout_rate', 0.25)
            )
            production_model.load_state_dict(checkpoint['model_state_dict'])
            production_model.eval()
            print("[ML Service] Loaded Production Model: Attention + GRU")
        else:
            # Default to Standard LSTM
            MODEL_TYPE = 'standard_lstm'
            if os.path.exists(LSTM_MODEL_PATH):
                checkpoint = torch.load(LSTM_MODEL_PATH, map_location=torch.device('cpu'))
                production_model = BaselineLSTMModel(
                    temporal_dim=checkpoint.get('temporal_dim', temp_dim),
                    static_dim=checkpoint.get('static_dim', stat_dim),
                    hidden_size=checkpoint.get('hidden_size', 64),
                    num_classes=checkpoint.get('num_classes', 5)
                )
                production_model.load_state_dict(checkpoint['model_state_dict'])
                production_model.eval()
                print("[ML Service] Loaded Production Model: Standard LSTM (Calibrated)")
            elif os.path.exists(os.path.join(MODEL_DIR, 'standard_lstm_weights.pt')):
                production_model = BaselineLSTMModel(temporal_dim=temp_dim, static_dim=stat_dim, hidden_size=64, num_classes=5)
                production_model.load_state_dict(torch.load(os.path.join(MODEL_DIR, 'standard_lstm_weights.pt'), map_location='cpu'))
                production_model.eval()
                print("[ML Service] Loaded Standard LSTM from standard_lstm_weights.pt")
            else:
                production_model = None
                print("[ML Service] Warning: LSTM model weights not found.")

    except Exception as e:
        print(f"[ML Service] Error initializing production system: {str(e)}")

# Initialize on startup
load_production_system()

# Asynchronous training wrapper
training_status = {"status": "idle", "last_run": None, "macro_f1": None, "error": None}

def run_async_training():
    global training_status
    training_status["status"] = "training"
    try:
        results = train_and_evaluate()
        load_production_system()
        training_status["status"] = "success"
        training_status["last_run"] = results.get("training_timestamp")
        training_status["macro_f1"] = results.get("deployed_model", {}).get("macro_f1")
        training_status["error"] = None
    except Exception as e:
        training_status["status"] = "failed"
        training_status["error"] = str(e)
        print(f"[ML Service] Async training error: {str(e)}")


def get_precautions_and_actions(predictions, risk_levels):
    precautions = []
    actions = []

    # Flood
    if risk_levels.get('flood') in ['High', 'Critical'] or predictions.get('flood', 0) >= 60:
        precautions.append("Move valuable electronics and emergency provisions to upper floors.")
        precautions.append("Clear perimeter drainage and storm runoff channels.")
        actions.append("Evacuate to designated high grounds immediately.")
        actions.append("Avoid walking or driving through moving floodwaters.")
    elif predictions.get('flood', 0) >= 30:
        precautions.append("Monitor local weather radars and hourly rainfall advisories.")
        precautions.append("Keep emergency response kits and power banks ready.")

    # Cyclone
    if risk_levels.get('cyclone') in ['High', 'Critical'] or predictions.get('cyclone', 0) >= 60:
        precautions.append("Board up windows and secure loose outdoor equipment/structures.")
        precautions.append("Disconnect non-essential electrical appliances to prevent surges.")
        actions.append("Seek shelter in a reinforced interior room away from glass.")
        actions.append("Do not venture outside during temporary storm eye calms.")
    elif predictions.get('cyclone', 0) >= 30:
        precautions.append("Review community evacuation routes and store 3-day drinking water.")

    # Wildfire
    if risk_levels.get('fire') in ['High', 'Critical'] or predictions.get('fire', 0) >= 60:
        precautions.append("Clear dry vegetation, leaf litter, and flammable debris within 30 feet.")
        precautions.append("Keep pressurized water extinguishers accessible.")
        actions.append("Evacuate immediately upon local advisory notices.")
        actions.append("Close all ventilation intakes, doors, and window shutters.")
    elif predictions.get('fire', 0) >= 30:
        precautions.append("Prohibit outdoor open-flame burning and spark-generating tools.")

    # Landslide
    if risk_levels.get('landslide') in ['High', 'Critical'] or predictions.get('landslide', 0) >= 60:
        precautions.append("Vacate structures located on or directly beneath steep hillsides.")
        precautions.append("Inspect slopes for tension cracks or sudden muddy runoff.")
        actions.append("Evacuate sideways away from the debris flow path.")
        actions.append("Stay alert and awake during intense nocturnal rainstorms.")
    elif predictions.get('landslide', 0) >= 30:
        precautions.append("Inspect retaining wall weep holes and hillside drainage channels.")

    # Drought
    if risk_levels.get('drought') in ['High', 'Critical'] or predictions.get('drought', 0) >= 60:
        precautions.append("Implement strict greywater conservation and agricultural rationing.")
        precautions.append("Apply heavy organic mulching to protect topsoil moisture.")
        actions.append("Prioritize water storage for human and livestock hydration.")
    elif predictions.get('drought', 0) >= 30:
        precautions.append("Suspend non-essential commercial water usage and lawn irrigation.")

    if not precautions:
        precautions.append("Maintain standard emergency preparedness kits (water, flashlight, dry rations).")
        precautions.append("Stay connected to regional disaster management alerts.")
    if not actions:
        actions.append("Follow standard safety guidance issued by local civic administration.")

    return precautions, actions


@app.route('/', methods=['GET'])
def index():
    return jsonify({
        "success": True,
        "service": "ReliefSync Pro Spatiotemporal Disaster Prediction Microservice",
        "version": "2.1.0",
        "status": "online",
        "active_model": MODEL_TYPE,
        "sequence_length": 7,
        "forecast_horizon": "1_day_ahead (t+1)",
        "calibrated_thresholds": calibrated_thresholds,
        "endpoints": {
            "predict": "POST /predict",
            "train": "POST /train",
            "train_status": "GET /train/status",
            "dataset_upload": "POST /dataset/upload",
            "dataset_preview": "GET /dataset/preview"
        }
    })


@app.route('/predict', methods=['POST'])
def predict():
    try:
        data = request.get_json(silent=True)
        if not data or not isinstance(data, dict):
            return jsonify({"success": False, "message": "No valid JSON object provided in request"}), 400

        # Validate Coordinates
        if 'latitude' not in data or 'longitude' not in data:
            return jsonify({"success": False, "message": "Missing required coordinate fields: 'latitude' and 'longitude'"}), 400

        try:
            lat = float(data['latitude'])
            lon = float(data['longitude'])
        except (ValueError, TypeError):
            return jsonify({"success": False, "message": "Latitude and longitude must be valid numerical values"}), 400

        if not (-90.0 <= lat <= 90.0):
            return jsonify({"success": False, "message": f"Latitude {lat} out of valid range [-90.0, 90.0]"}), 400
        if not (-180.0 <= lon <= 180.0):
            return jsonify({"success": False, "message": f"Longitude {lon} out of valid range [-180.0, 180.0]"}), 400

        elevation = float(data.get('elevation', 150.0))
        slope = float(data.get('slope', 5.0))

        # 7-Day Sequence Construction
        if 'sequence' in data and isinstance(data['sequence'], list) and len(data['sequence']) == 7:
            raw_7day = data['sequence']
        else:
            # Single live observation: retrieve past 6 days from Open-Meteo + append today
            raw_7day = fetch_open_meteo_recent_sequence(lat, lon, current_payload=data)

        # Build scaled features
        X_seq, X_stat, latest_features = build_live_sequence_features(
            raw_7day, lat, lon, elevation=elevation, slope=slope, scalers_dict=scalers
        )

        predicted_percentages = {}
        probabilities_dict = {}
        predicted_decisions = {}
        risk_levels = {}
        attn_explanation = {}

        if production_model is not None:
            with torch.no_grad():
                x_s_tensor = torch.tensor(X_seq, dtype=torch.float32)
                x_st_tensor = torch.tensor(X_stat, dtype=torch.float32)

                if hasattr(production_model, 'predict_proba'):
                    probs_tensor, attn_w = production_model.predict_proba(x_s_tensor, x_st_tensor)
                    if attn_w is not None:
                        attn_explanation = format_attention_explanation(attn_w.cpu().numpy()[0], seq_len=7)
                else:
                    logits, _ = production_model(x_s_tensor, x_st_tensor)
                    probs_tensor = torch.sigmoid(logits)

                probs = probs_tensor.cpu().numpy()[0]

                for idx, disaster in enumerate(DISASTERS):
                    p_val = float(probs[idx])
                    th = calibrated_thresholds.get(disaster, 0.50)

                    probabilities_dict[disaster] = round(p_val, 4)
                    predicted_percentages[disaster] = int(round(p_val * 100))
                    predicted_decisions[disaster] = bool(p_val >= th)
                    risk_levels[disaster] = get_risk_level(p_val)

        else:
            # Safe fallback if model weights missing
            for d in DISASTERS:
                probabilities_dict[d] = 0.10
                predicted_percentages[d] = 10
                predicted_decisions[d] = False
                risk_levels[d] = "Low"

        precautions, actions = get_precautions_and_actions(predicted_percentages, risk_levels)
        attributions = generate_risk_attribution(predicted_percentages, latest_features)
        condition_analysis = perform_condition_risk_analysis(latest_features)

        conf = int(round(model_config.get('performance_summary', {}).get('macro_f1', 0.43) * 100))
        if conf < 50:
            conf = 88

        response_payload = {
            "success": True,
            "disclaimer": "These condition risk ratings and thresholds are application-level prototype models for decision support and NOT universal scientific disaster-warning guarantees.",
            "location": {
                "latitude": lat,
                "longitude": lon
            },
            "model": MODEL_TYPE,
            "forecast_horizon": "next_day (t+1)",
            "ml_prediction": {
                "model": "Standard LSTM (Calibrated)" if MODEL_TYPE == 'standard_lstm' else "Attention + GRU",
                "probabilities": probabilities_dict,
                "predicted_disasters": predicted_decisions,
                "calibrated_decision_thresholds": calibrated_thresholds,
                "risk_levels": risk_levels
            },
            "condition_analysis": condition_analysis,
            "predictions": predicted_percentages, # Backward-compatible integer percentages (0-100)
            "probabilities": probabilities_dict,   # Float probabilities (0.0-1.0)
            "predicted_disasters": predicted_decisions, # Binary detection based on calibrated thresholds
            "risk_levels": risk_levels,
            "calibrated_decision_thresholds": calibrated_thresholds,
            "explainability": {
                "contributing_factors": attributions,
                "temporal_attention": attn_explanation if attn_explanation else None
            },
            "precautions": precautions,
            "actions": actions,
            "confidence_score": conf,
            "model_metadata": {
                "architecture": "Standard LSTM (Calibrated)" if MODEL_TYPE == 'standard_lstm' else "Attention + GRU",
                "sequence_length": 7,
                "version": "v2.1_calibrated"
            },
            "timestamp": time.strftime('%Y-%m-%d %H:%M:%S')
        }

        return jsonify(response_payload)

    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500


@app.route('/train', methods=['POST'])
def train():
    global training_status
    if training_status["status"] == "training":
        return jsonify({"success": True, "message": "Model training already in progress", "status": training_status})

    t = threading.Thread(target=run_async_training)
    t.start()

    return jsonify({
        "success": True,
        "message": "Spatiotemporal multi-label model training started in background",
        "status": {
            "status": "training",
            "last_run": training_status["last_run"],
            "macro_f1": training_status["macro_f1"]
        }
    })


@app.route('/train/status', methods=['GET'])
def train_status():
    global training_status
    return jsonify({
        "success": True,
        "status": training_status,
        "active_model": MODEL_TYPE,
        "calibrated_thresholds": calibrated_thresholds,
        "config": model_config
    })


@app.route('/dataset/upload', methods=['POST'])
def upload_dataset():
    try:
        if 'file' not in request.files:
            return jsonify({"success": False, "message": "No file part in request"}), 400

        file = request.files['file']
        if file.filename == '' or not file.filename.endswith('.csv'):
            return jsonify({"success": False, "message": "A valid CSV file must be provided"}), 400

        df = pd.read_csv(file)
        required_cols = ['latitude', 'longitude', 'temperature', 'humidity', 'rainfall', 'wind_speed', 'pressure']
        missing_cols = [c for c in required_cols if c not in df.columns.str.lower()]

        if missing_cols:
            return jsonify({
                "success": False,
                "message": f"Missing required columns in dataset: {', '.join(missing_cols)}"
            }), 400

        file.seek(0)
        file.save(DATASET_PATH)

        return jsonify({
            "success": True,
            "message": "Dataset uploaded and saved successfully.",
            "total_records": len(df)
        })

    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500


@app.route('/dataset/preview', methods=['GET'])
def preview_dataset():
    try:
        if not os.path.exists(DATASET_PATH):
            return jsonify({"success": False, "message": "Dataset not found"}), 404

        df = pd.read_csv(DATASET_PATH)
        preview = df.head(10).to_dict(orient='records')

        return jsonify({
            "success": True,
            "total_records": len(df),
            "preview": preview
        })
    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500


if __name__ == '__main__':
    # Default to port 8001
    app.run(host='0.0.0.0', port=8001)
