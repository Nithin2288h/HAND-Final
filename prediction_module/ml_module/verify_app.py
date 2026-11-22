import requests
import json

BASE_URL = 'http://localhost:8001'

def run_tests():
    print("Executing ML Prediction server sanity tests...")
    
    # 1. Test Dataset Preview
    print("\n--- Testing GET /dataset/preview ---")
    try:
        r = requests.get(f"{BASE_URL}/dataset/preview")
        if r.status_code == 200:
            res = r.json()
            print(f"Success: True, Total records: {res.get('total_records')}")
            print(f"Preview row count: {len(res.get('preview', []))}")
            if res.get('preview'):
                print("First record:", res.get('preview')[0])
        else:
            print(f"Error {r.status_code}: {r.text}")
    except Exception as e:
        print("Connection failed:", str(e))

    # 2. Test Predict Risk
    print("\n--- Testing POST /predict ---")
    payload = {
        "latitude": 13.0827,
        "longitude": 80.2707,
        "temperature": 41.2,   # High temperature
        "humidity": 15.0,       # Low humidity
        "rainfall": 2.0,        # Low rain
        "wind_speed": 45.0,     # High wind
        "pressure": 1012.0,
        "season": "summer",
        "month": 5
    }
    
    try:
        r = requests.post(f"{BASE_URL}/predict", json=payload)
        if r.status_code == 200:
            res = r.json()
            print("Predictions Output:")
            print(json.dumps(res.get('predictions'), indent=2))
            print("Risk Levels Output:")
            print(json.dumps(res.get('risk_levels'), indent=2))
            print(f"Confidence Score: {res.get('confidence_score')}%")
            print("Precautions Count:", len(res.get('precautions', [])))
            print("Emergency Actions Count:", len(res.get('actions', [])))
        else:
            print(f"Error {r.status_code}: {r.text}")
    except Exception as e:
        print("Prediction request failed:", str(e))

    # 3. Test Train Status
    print("\n--- Testing GET /train/status ---")
    try:
        r = requests.get(f"{BASE_URL}/train/status")
        if r.status_code == 200:
            res = r.json()
            print(json.dumps(res, indent=2))
        else:
            print(f"Error {r.status_code}: {r.text}")
    except Exception as e:
        print("Status request failed:", str(e))

if __name__ == '__main__':
    run_tests()
