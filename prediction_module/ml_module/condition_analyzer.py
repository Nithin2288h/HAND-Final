"""
Condition-Based Risk Classification Layer for ReliefSync Pro.

DISCLAIMER:
These environmental risk ratings and threshold rules are prototype/application-level
heuristics designed for operational decision-support and interpretability.
They are NOT scientifically validated universal disaster-warning thresholds.
"""

from typing import Dict, Any, List

DISASTERS = ['flood', 'cyclone', 'fire', 'landslide', 'drought']

def classify_parameter(val: float, thresholds: tuple, reverse: bool = False) -> str:
    """
    thresholds: (low_max, med_max, high_max)
    if reverse is False: higher is worse (val < low_max -> LOW, etc.)
    if reverse is True: lower is worse (val > low_max -> LOW, etc.)
    """
    t_low, t_med, t_high = thresholds
    if not reverse:
        if val < t_low:
            return "LOW"
        elif val < t_med:
            return "MEDIUM"
        elif val < t_high:
            return "HIGH"
        else:
            return "CRITICAL"
    else:
        # Lower value = higher risk
        if val > t_low:
            return "LOW"
        elif val > t_med:
            return "MEDIUM"
        elif val > t_high:
            return "HIGH"
        else:
            return "CRITICAL"

LEVEL_SCORES = {"LOW": 1, "MEDIUM": 2, "HIGH": 3, "CRITICAL": 4}
SCORE_TO_LEVEL = {1: "LOW", 2: "MEDIUM", 3: "HIGH", 4: "CRITICAL"}


def analyze_flood_conditions(features: Dict[str, float]) -> Dict[str, Any]:
    r24 = float(features.get('rainfall', 0.0))
    r3d = float(features.get('rainfall_sum_3d', r24 * 1.5))
    r7d = float(features.get('rainfall_sum_7d', r24 * 3.0))
    hum = float(features.get('humidity', 60.0))
    elev = float(features.get('elevation', 150.0))
    press = float(features.get('pressure', 1013.0))

    cat_r24 = classify_parameter(r24, (20.0, 50.0, 100.0))
    cat_r3d = classify_parameter(r3d, (50.0, 100.0, 200.0))
    cat_r7d = classify_parameter(r7d, (100.0, 200.0, 350.0))
    cat_hum = classify_parameter(hum, (70.0, 80.0, 90.0))
    cat_elev = classify_parameter(elev, (200.0, 100.0, 50.0), reverse=True)
    cat_press = classify_parameter(press, (1010.0, 1000.0, 990.0), reverse=True)

    contributing = {
        "rainfall_24h": {"value": round(r24, 1), "unit": "mm", "rating": cat_r24},
        "rainfall_3d": {"value": round(r3d, 1), "unit": "mm", "rating": cat_r3d},
        "rainfall_7d": {"value": round(r7d, 1), "unit": "mm", "rating": cat_r7d},
        "humidity": {"value": round(hum, 1), "unit": "%", "rating": cat_hum},
        "elevation": {"value": round(elev, 1), "unit": "m", "rating": cat_elev},
        "pressure": {"value": round(press, 1), "unit": "hPa", "rating": cat_press}
    }

    triggered = []
    # Compound rule evaluations
    if r3d > 200 and elev < 50:
        triggered.append(f"Severe 3-day rainfall ({r3d:.1f}mm) combined with very low-lying terrain ({elev:.1f}m)")
    elif r3d > 100 and elev < 100:
        triggered.append(f"Elevated 3-day rainfall ({r3d:.1f}mm) in flood-prone low elevation zone ({elev:.1f}m)")

    if r24 > 100:
        triggered.append(f"Extreme 24-hour downpour ({r24:.1f}mm)")
    if r7d > 350:
        triggered.append(f"Prolonged heavy catchment saturation ({r7d:.1f}mm in 7 days)")

    # Weighted score: rainfall parameters carry 60%, elevation 20%, humidity & pressure 20%
    w_score = (
        0.25 * LEVEL_SCORES[cat_r24] +
        0.25 * LEVEL_SCORES[cat_r3d] +
        0.10 * LEVEL_SCORES[cat_r7d] +
        0.20 * LEVEL_SCORES[cat_elev] +
        0.10 * LEVEL_SCORES[cat_hum] +
        0.10 * LEVEL_SCORES[cat_press]
    )

    if (r3d > 200 and elev < 50) or (r24 > 100 and elev < 100):
        final_level = "CRITICAL"
    elif (r3d > 100 and elev < 100) or w_score >= 3.0:
        final_level = "HIGH"
    elif w_score >= 2.0:
        final_level = "MEDIUM"
    else:
        final_level = "LOW"

    return {
        "condition_risk_level": final_level,
        "risk_score": round((w_score - 1.0) / 3.0, 2),
        "contributing_parameters": contributing,
        "triggered_conditions": triggered
    }


def analyze_cyclone_conditions(features: Dict[str, float]) -> Dict[str, Any]:
    wind = float(features.get('wind_speed', 15.0))
    press = float(features.get('pressure', 1012.0))
    r24 = float(features.get('rainfall', 0.0))
    hum = float(features.get('humidity', 60.0))

    cat_wind = classify_parameter(wind, (40.0, 75.0, 120.0))
    cat_press = classify_parameter(press, (1000.0, 990.0, 950.0), reverse=True)
    cat_r24 = classify_parameter(r24, (50.0, 100.0, 200.0))
    cat_hum = classify_parameter(hum, (70.0, 80.0, 90.0))

    contributing = {
        "wind_speed": {"value": round(wind, 1), "unit": "km/h", "rating": cat_wind},
        "pressure": {"value": round(press, 1), "unit": "hPa", "rating": cat_press},
        "rainfall_24h": {"value": round(r24, 1), "unit": "mm", "rating": cat_r24},
        "humidity": {"value": round(hum, 1), "unit": "%", "rating": cat_hum}
    }

    triggered = []
    if wind > 120 or press < 950:
        triggered.append(f"Very severe cyclonic winds ({wind:.1f} km/h) or extreme barometric drop ({press:.1f} hPa)")
    elif wind > 75 and press < 990:
        triggered.append(f"Gale-force cyclonic winds ({wind:.1f} km/h) with steep low pressure ({press:.1f} hPa)")
    elif wind > 40:
        triggered.append(f"Strong squally wind conditions ({wind:.1f} km/h)")

    # Wind speed has heavy influence (50%), pressure (30%), rain (10%), humidity (10%)
    w_score = (
        0.50 * LEVEL_SCORES[cat_wind] +
        0.30 * LEVEL_SCORES[cat_press] +
        0.10 * LEVEL_SCORES[cat_r24] +
        0.10 * LEVEL_SCORES[cat_hum]
    )

    if wind > 120 or press < 950 or (wind > 90 and press < 970):
        final_level = "CRITICAL"
    elif (wind > 75 and press < 990) or w_score >= 3.0:
        final_level = "HIGH"
    elif w_score >= 2.0:
        final_level = "MEDIUM"
    else:
        final_level = "LOW"

    return {
        "condition_risk_level": final_level,
        "risk_score": round((w_score - 1.0) / 3.0, 2),
        "contributing_parameters": contributing,
        "triggered_conditions": triggered
    }


def analyze_fire_conditions(features: Dict[str, float]) -> Dict[str, Any]:
    temp = float(features.get('temperature', 25.0))
    hum = float(features.get('humidity', 50.0))
    wind = float(features.get('wind_speed', 10.0))
    r7d = float(features.get('rainfall_sum_7d', features.get('rainfall', 0.0) * 3.0))

    cat_temp = classify_parameter(temp, (28.0, 35.0, 42.0))
    cat_hum = classify_parameter(hum, (50.0, 35.0, 20.0), reverse=True)
    cat_wind = classify_parameter(wind, (15.0, 30.0, 50.0))
    cat_r7d = classify_parameter(r7d, (20.0, 5.0, 1.0), reverse=True)

    contributing = {
        "temperature": {"value": round(temp, 1), "unit": "°C", "rating": cat_temp},
        "humidity": {"value": round(hum, 1), "unit": "%", "rating": cat_hum},
        "wind_speed": {"value": round(wind, 1), "unit": "km/h", "rating": cat_wind},
        "rainfall_7d": {"value": round(r7d, 1), "unit": "mm", "rating": cat_r7d}
    }

    triggered = []
    if temp > 40 and hum < 25 and wind > 30:
        triggered.append(f"Extreme fire weather: intense heat ({temp:.1f}°C), arid air ({hum:.1f}%), and strong winds ({wind:.1f} km/h)")
    elif temp > 35 and hum < 35:
        triggered.append(f"High wildfire vulnerability from elevated temperatures ({temp:.1f}°C) and dry air ({hum:.1f}%)")

    w_score = (
        0.35 * LEVEL_SCORES[cat_temp] +
        0.35 * LEVEL_SCORES[cat_hum] +
        0.20 * LEVEL_SCORES[cat_wind] +
        0.10 * LEVEL_SCORES[cat_r7d]
    )

    if (temp > 42 and hum < 20) or (temp > 38 and hum < 25 and wind > 35):
        final_level = "CRITICAL"
    elif (temp > 35 and hum < 35 and wind > 25) or w_score >= 3.0:
        final_level = "HIGH"
    elif w_score >= 2.0:
        final_level = "MEDIUM"
    else:
        final_level = "LOW"

    return {
        "condition_risk_level": final_level,
        "risk_score": round((w_score - 1.0) / 3.0, 2),
        "contributing_parameters": contributing,
        "triggered_conditions": triggered
    }


def analyze_landslide_conditions(features: Dict[str, float]) -> Dict[str, Any]:
    r24 = float(features.get('rainfall', 0.0))
    r3d = float(features.get('rainfall_sum_3d', r24 * 1.5))
    slope = float(features.get('slope', 5.0))
    elev = float(features.get('elevation', 150.0))

    cat_r3d = classify_parameter(r3d, (40.0, 90.0, 180.0))
    cat_slope = classify_parameter(slope, (8.0, 15.0, 30.0))
    cat_r24 = classify_parameter(r24, (30.0, 70.0, 130.0))
    cat_elev = classify_parameter(elev, (100.0, 300.0, 800.0))

    contributing = {
        "rainfall_3d": {"value": round(r3d, 1), "unit": "mm", "rating": cat_r3d},
        "slope": {"value": round(slope, 1), "unit": "°", "rating": cat_slope},
        "rainfall_24h": {"value": round(r24, 1), "unit": "mm", "rating": cat_r24},
        "elevation": {"value": round(elev, 1), "unit": "m", "rating": cat_elev}
    }

    triggered = []
    if slope > 25 and r3d > 150:
        triggered.append(f"Steep unstable slope ({slope:.1f}°) with massive moisture infiltration ({r3d:.1f}mm in 3 days)")
    elif slope > 15 and r3d > 80:
        triggered.append(f"Moderate-to-steep gradient ({slope:.1f}°) during persistent rainfall ({r3d:.1f}mm)")

    w_score = (
        0.40 * LEVEL_SCORES[cat_r3d] +
        0.35 * LEVEL_SCORES[cat_slope] +
        0.15 * LEVEL_SCORES[cat_r24] +
        0.10 * LEVEL_SCORES[cat_elev]
    )

    if (slope > 25 and r3d > 150) or (slope > 20 and r24 > 100):
        final_level = "CRITICAL"
    elif (slope > 15 and r3d > 80) or w_score >= 3.0:
        final_level = "HIGH"
    elif w_score >= 2.0:
        final_level = "MEDIUM"
    else:
        final_level = "LOW"

    return {
        "condition_risk_level": final_level,
        "risk_score": round((w_score - 1.0) / 3.0, 2),
        "contributing_parameters": contributing,
        "triggered_conditions": triggered
    }


def analyze_drought_conditions(features: Dict[str, float]) -> Dict[str, Any]:
    r7d = float(features.get('rainfall_sum_7d', features.get('rainfall', 0.0) * 3.0))
    temp = float(features.get('temperature', 25.0))
    hum = float(features.get('humidity', 60.0))

    cat_r7d = classify_parameter(r7d, (30.0, 10.0, 2.0), reverse=True)
    cat_temp = classify_parameter(temp, (27.0, 34.0, 40.0))
    cat_hum = classify_parameter(hum, (60.0, 45.0, 30.0), reverse=True)

    contributing = {
        "rainfall_7d": {"value": round(r7d, 1), "unit": "mm", "rating": cat_r7d},
        "temperature": {"value": round(temp, 1), "unit": "°C", "rating": cat_temp},
        "humidity": {"value": round(hum, 1), "unit": "%", "rating": cat_hum}
    }

    triggered = []
    if r7d < 2.0 and temp > 36 and hum < 30:
        triggered.append(f"Severe rainfall deficit ({r7d:.1f}mm) with extreme heat ({temp:.1f}°C) and arid atmosphere ({hum:.1f}%)")
    elif r7d < 5.0 and temp > 32:
        triggered.append(f"Prolonged dryness ({r7d:.1f}mm in 7 days) and sustained high temperatures ({temp:.1f}°C)")

    w_score = (
        0.50 * LEVEL_SCORES[cat_r7d] +
        0.30 * LEVEL_SCORES[cat_temp] +
        0.20 * LEVEL_SCORES[cat_hum]
    )

    if (r7d < 1.0 and temp > 38 and hum < 25) or w_score >= 3.5:
        final_level = "CRITICAL"
    elif (r7d < 3.0 and temp > 33) or w_score >= 3.0:
        final_level = "HIGH"
    elif w_score >= 2.0:
        final_level = "MEDIUM"
    else:
        final_level = "LOW"

    return {
        "condition_risk_level": final_level,
        "risk_score": round((w_score - 1.0) / 3.0, 2),
        "contributing_parameters": contributing,
        "triggered_conditions": triggered
    }


def perform_condition_risk_analysis(features: Dict[str, float]) -> Dict[str, Any]:
    """
    Evaluates physical/environmental condition risk for all 5 disaster types.
    """
    return {
        "flood": analyze_flood_conditions(features),
        "cyclone": analyze_cyclone_conditions(features),
        "fire": analyze_fire_conditions(features),
        "landslide": analyze_landslide_conditions(features),
        "drought": analyze_drought_conditions(features)
    }
