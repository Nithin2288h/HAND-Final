import pandas as pd
import numpy as np
import os
import joblib
import json
import urllib.request
from datetime import datetime, timedelta

from sequence_builder import DYNAMIC_FEATURES, STATIC_FEATURES, DISASTERS

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_SCALER_PATH = os.path.join(BASE_DIR, 'models', 'spatiotemporal_scaler.joblib')

def fetch_open_meteo_recent_sequence(lat, lon, current_payload=None):
    """
    Fetches past 6 days of daily weather from Open-Meteo and appends current day's live weather
    to form a complete, real 7-day meteorological sequence.
    """
    try:
        url = (
            f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
            f"&daily=temperature_2m_mean,relative_humidity_2m_mean,precipitation_sum,wind_speed_10m_max,surface_pressure_mean"
            f"&past_days=6&forecast_days=1&timezone=auto"
        )
        req = urllib.request.Request(url, headers={'User-Agent': 'ReliefSyncPro/2.0'})
        with urllib.request.urlopen(req, timeout=4) as response:
            data = json.loads(response.read().decode())
            daily = data.get('daily', {})
            
            times = daily.get('time', [])
            temps = daily.get('temperature_2m_mean', [])
            hums = daily.get('relative_humidity_2m_mean', [])
            rains = daily.get('precipitation_sum', [])
            winds = daily.get('wind_speed_10m_max', [])
            press = daily.get('surface_pressure_mean', [])

            if len(times) >= 7:
                # Use first 7 days (6 past days + today)
                rows = []
                for i in range(7):
                    dt = datetime.strptime(times[i], "%Y-%m-%d")
                    t_val = float(temps[i]) if temps[i] is not None else 25.0
                    h_val = float(hums[i]) if hums[i] is not None else 60.0
                    r_val = float(rains[i]) if rains[i] is not None else 0.0
                    w_val = float(winds[i]) if winds[i] is not None else 10.0
                    p_val = float(press[i]) if press[i] is not None else 1013.0

                    # For the last day, override with live payload if provided
                    if i == 6 and current_payload:
                        t_val = float(current_payload.get('temperature', t_val))
                        h_val = float(current_payload.get('humidity', h_val))
                        r_val = float(current_payload.get('rainfall', r_val))
                        w_val = float(current_payload.get('wind_speed', w_val))
                        p_val = float(current_payload.get('pressure', p_val))

                    rows.append({
                        'day': dt.timetuple().tm_yday,
                        'month': dt.month,
                        'temperature': t_val,
                        'humidity': h_val,
                        'rainfall': r_val,
                        'wind_speed': w_val,
                        'pressure': p_val
                    })
                return rows
    except Exception as e:
        print(f"[Open-Meteo Integration] Fallback to synthetic recent sequence: {e}")

    # Fallback: synthesize plausible past 6 days leading to current day
    now = datetime.now()
    curr_t = float(current_payload.get('temperature', 25.0)) if current_payload else 25.0
    curr_h = float(current_payload.get('humidity', 60.0)) if current_payload else 60.0
    curr_r = float(current_payload.get('rainfall', 0.0)) if current_payload else 0.0
    curr_w = float(current_payload.get('wind_speed', 10.0)) if current_payload else 10.0
    curr_p = float(current_payload.get('pressure', 1013.0)) if current_payload else 1013.0

    rows = []
    for step in range(6, -1, -1):
        dt = now - timedelta(days=step)
        factor = (6 - step) / 6.0
        rows.append({
            'day': dt.timetuple().tm_yday,
            'month': dt.month,
            'temperature': curr_t + (np.sin(step) * 1.2),
            'humidity': np.clip(curr_h + (np.cos(step) * 3.0), 10.0, 100.0),
            'rainfall': max(0.0, curr_r * factor),
            'wind_speed': max(0.0, curr_w + (step * 0.5)),
            'pressure': curr_p + (step * 0.8)
        })
    return rows


def build_live_sequence_features(raw_7day_records, lat, lon, elevation=150.0, slope=5.0, scalers_dict=None):
    """
    Transforms a list of 7 daily dictionary records into scaled (1, 7, D_dyn) and (1, D_stat) tensors.
    """
    df = pd.DataFrame(raw_7day_records)
    
    # Cyclical temporal features
    df['sin_month'] = np.sin(2 * np.pi * df['month'] / 12.0)
    df['cos_month'] = np.cos(2 * np.pi * df['month'] / 12.0)
    df['sin_day_of_year'] = np.sin(2 * np.pi * df['day'] / 365.0)
    df['cos_day_of_year'] = np.cos(2 * np.pi * df['day'] / 365.0)
    
    # Engineered trends over the 7 days
    df['rainfall_sum_3d'] = df['rainfall'].rolling(3, min_periods=1).sum()
    df['rainfall_sum_7d'] = df['rainfall'].rolling(7, min_periods=1).sum()
    df['pressure_change_24h'] = df['pressure'].diff(1).fillna(0.0)
    df['temperature_trend_3d'] = df['temperature'].diff(2).fillna(0.0)
    
    # Ensure all dynamic feature columns exist
    for col in DYNAMIC_FEATURES:
        if col not in df.columns:
            df[col] = 0.0
            
    dyn_matrix = df[DYNAMIC_FEATURES].values # (7, 13)
    static_vector = np.array([float(lat), float(lon), float(elevation), float(slope)]) # (4,)

    if scalers_dict and 'dynamic_scaler' in scalers_dict and 'static_scaler' in scalers_dict:
        dyn_scaler = scalers_dict['dynamic_scaler']
        stat_scaler = scalers_dict['static_scaler']
        
        dyn_scaled = dyn_scaler.transform(dyn_matrix) # (7, 13)
        stat_scaled = stat_scaler.transform(static_vector.reshape(1, -1)) # (1, 4)
        
        X_seq = np.expand_dims(dyn_scaled, axis=0) # (1, 7, 13)
        X_stat = stat_scaled # (1, 4)
    else:
        X_seq = np.expand_dims(dyn_matrix, axis=0)
        X_stat = static_vector.reshape(1, -1)

    latest_features = df.iloc[-1].to_dict()
    latest_features['elevation'] = elevation
    latest_features['slope'] = slope

    return X_seq, X_stat, latest_features


def get_risk_level(prob):
    """
    Configurable engineering risk thresholds.
    0.00-0.30: Low
    0.30-0.60: Moderate
    0.60-0.80: High
    0.80-1.00: Critical
    """
    if prob < 0.30:
        return "Low"
    elif prob < 0.60:
        return "Moderate"
    elif prob < 0.80:
        return "High"
    else:
        return "Critical"
