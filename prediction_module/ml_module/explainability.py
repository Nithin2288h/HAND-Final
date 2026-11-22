import numpy as np

DISASTERS = ['flood', 'cyclone', 'fire', 'landslide', 'drought']

def format_attention_explanation(attn_weights, seq_len=7):
    """
    Converts raw attention weights (shape: (seq_len,)) into human-readable daily timeline attributions.
    """
    if attn_weights is None:
        return {}
    
    if hasattr(attn_weights, 'cpu'):
        attn_weights = attn_weights.cpu().numpy()
        
    attn_weights = np.squeeze(attn_weights)
    if len(attn_weights) != seq_len:
        return {}
    
    timeline = {}
    for idx, w in enumerate(attn_weights):
        day_offset = idx - (seq_len - 1)
        day_label = "Today (Day 0)" if day_offset == 0 else f"Day {day_offset}"
        timeline[day_label] = float(np.round(w * 100, 2))
        
    return {
        "daily_attention_percentages": timeline,
        "peak_influence_day": max(timeline, key=timeline.get)
    }


def generate_risk_attribution(predictions, latest_weather_features):
    """
    Generates transparent feature attribution explaining which meteorological/terrain
    factors contributed to high/critical disaster risks.
    Note: These are model-attribution diagnostics, not scientific causal proof.
    """
    attributions = {}
    
    temp = latest_weather_features.get('temperature', 25.0)
    hum = latest_weather_features.get('humidity', 50.0)
    rain = latest_weather_features.get('rainfall', 0.0)
    wind = latest_weather_features.get('wind_speed', 10.0)
    press = latest_weather_features.get('pressure', 1013.0)
    rain_3d = latest_weather_features.get('rainfall_sum_3d', rain * 1.5)
    rain_7d = latest_weather_features.get('rainfall_sum_7d', rain * 3.0)
    slope = latest_weather_features.get('slope', 5.0)
    elev = latest_weather_features.get('elevation', 150.0)
    
    # Flood
    if predictions.get('flood', 0) >= 30:
        flood_factors = []
        if rain > 50 or rain_3d > 100 or rain_7d > 150:
            flood_factors.append(f"Heavy rainfall accumulation (Recent: {rain:.1f}mm, 3-Day Sum: {rain_3d:.1f}mm)")
        if elev < 600:
            flood_factors.append(f"Low-lying terrain elevation ({elev:.1f}m)")
        if slope < 8.0:
            flood_factors.append(f"Flat drainage slope ({slope:.1f}°)")
        attributions['flood'] = flood_factors if flood_factors else ["Elevated moisture and precipitation levels."]

    # Cyclone
    if predictions.get('cyclone', 0) >= 30:
        cyclone_factors = []
        if wind > 50:
            cyclone_factors.append(f"Severe sustained wind speeds ({wind:.1f} km/h)")
        if press < 995:
            cyclone_factors.append(f"Steep barometric pressure depression ({press:.1f} hPa)")
        attributions['cyclone'] = cyclone_factors if cyclone_factors else ["Low pressure system with gusty wind patterns."]

    # Wildfire
    if predictions.get('fire', 0) >= 30:
        fire_factors = []
        if temp > 32:
            fire_factors.append(f"Extreme ambient temperature ({temp:.1f}°C)")
        if hum < 35:
            fire_factors.append(f"Critically dry air / low relative humidity ({hum:.1f}%)")
        if wind > 20:
            fire_factors.append(f"Dry wind acceleration ({wind:.1f} km/h)")
        attributions['fire'] = fire_factors if fire_factors else ["High heat with low atmospheric moisture."]

    # Landslide
    if predictions.get('landslide', 0) >= 30:
        landslide_factors = []
        if slope > 15:
            landslide_factors.append(f"Steep geographical slope angle ({slope:.1f}°)")
        if rain > 60 or rain_3d > 120:
            landslide_factors.append(f"Prolonged soil saturation from rain ({rain_3d:.1f}mm in 3 days)")
        attributions['landslide'] = landslide_factors if landslide_factors else ["Unfavorable terrain slope combined with elevated rainfall."]

    # Drought
    if predictions.get('drought', 0) >= 30:
        drought_factors = []
        if rain_7d < 5.0 and rain < 2.0:
            drought_factors.append(f"Persistent precipitation deficit (7-Day Sum: {rain_7d:.1f}mm)")
        if temp > 30:
            drought_factors.append(f"High sustained evaporative temperature ({temp:.1f}°C)")
        if hum < 35:
            drought_factors.append(f"Prolonged low ambient humidity ({hum:.1f}%)")
        attributions['drought'] = drought_factors if drought_factors else ["Extended dry spell with zero precipitation."]

    return attributions
