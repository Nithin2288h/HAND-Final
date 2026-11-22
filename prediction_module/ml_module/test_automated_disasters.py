import requests
import json
import time

BACKEND_URL = 'http://localhost:5000/api'

def run_automated_test():
    print("==================================================================")
    print("Testing Automated AI Disaster Warning System...")
    print("==================================================================")

    # 1. Login as Admin
    print("\n[Step 1] Logging in as Admin (admin@reliefsync.com)...")
    login_payload = {
        "email": "admin@reliefsync.com",
        "password": "admin123"
    }
    try:
        r = requests.post(f"{BACKEND_URL}/auth/login", json=login_payload)
        if r.status_code == 200:
            res = r.json()
            token = res.get('token')
            print("  -> Login Successful! Token received.")
        else:
            print(f"  -> Login Failed: {r.status_code} {r.text}")
            return
    except Exception as e:
        print("  -> Connection to backend failed:", str(e))
        return

    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json"
    }

    # 2. Trigger high-risk prediction
    print("\n[Step 2] Triggering a high rainfall prediction designed to breach 50% flood probability...")
    predict_payload = {
        "latitude": 13.0827,
        "longitude": 80.2707,
        "temperature": 24.5,
        "humidity": 95.0,
        "rainfall": 350.0,    # Very high rainfall to trigger flood
        "wind_speed": 12.0,
        "pressure": 1002.0,
        "season": "Monsoon",
        "month": 7
    }
    
    try:
        r = requests.post(f"{BACKEND_URL}/prediction/predict", headers=headers, json=predict_payload)
        if r.status_code == 200:
            res = r.json()
            print("  -> Prediction API Response:")
            print("     Predictions:", json.dumps(res.get('predictions'), indent=2))
            print("     Risk Levels:", json.dumps(res.get('risk_levels'), indent=2))
        else:
            print(f"  -> Prediction failed: {r.status_code} {r.text}")
            return
    except Exception as e:
        print("  -> Request failed:", str(e))
        return

    # Wait 1 second for socket/DB update
    time.sleep(1)

    # 3. Retrieve active disasters to verify auto-creation
    print("\n[Step 3] Fetching active disasters list to verify warning creation...")
    try:
        r = requests.get(f"{BACKEND_URL}/disasters?status=Active", headers=headers)
        if r.status_code == 200:
            disasters = r.json().get('disasters', [])
            print(f"  -> Found {len(disasters)} active disasters.")
            
            auto_alerts = [d for d in disasters if "AI Auto-Alert" in d.get('name', '')]
            
            if auto_alerts:
                print("\nSUCCESS: Automated AI Disaster Warning Verified!")
                for idx, alert in enumerate(auto_alerts):
                    print(f"\nAlert #{idx+1}:")
                    print(f"  - Name: {alert.get('name')}")
                    print(f"  - Type: {alert.get('type')}")
                    print(f"  - Severity: {alert.get('severity')}")
                    print(f"  - Description: {alert.get('description')}")
                    print(f"  - Coordinates: ({alert.get('latitude')}, {alert.get('longitude')})")
            else:
                print("\nFAILURE: No 'AI Auto-Alert' found in active disasters list.")
        else:
            print(f"  -> Failed to retrieve disasters: {r.status_code} {r.text}")
    except Exception as e:
        print("  -> Request failed:", str(e))

if __name__ == '__main__':
    run_automated_test()
