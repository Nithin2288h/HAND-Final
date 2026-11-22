import unittest
import json
import os
import sys

# Ensure module path is in sys.path
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from app import app, load_production_system

class TestProductionIntegration(unittest.TestCase):
    
    @classmethod
    def setUpClass(cls):
        app.config['TESTING'] = True
        cls.client = app.test_client()
        load_production_system()

    def test_a_index_endpoint(self):
        """Test GET / health check endpoint."""
        res = self.client.get('/')
        self.assertEqual(res.status_code, 200)
        data = res.get_json()
        self.assertTrue(data['success'])
        self.assertIn('endpoints', data)
        self.assertIn('calibrated_thresholds', data)

    def test_b_valid_predict_single_point(self):
        """Test POST /predict with a single live GPS coordinate."""
        payload = {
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
        res = self.client.post('/predict', data=json.dumps(payload), content_type='application/json')
        self.assertEqual(res.status_code, 200)
        data = res.get_json()

        # Check success and structure
        self.assertTrue(data['success'])
        self.assertEqual(data['model'], 'standard_lstm')
        self.assertIn('predictions', data)
        self.assertIn('probabilities', data)
        self.assertIn('risk_levels', data)
        self.assertIn('predicted_disasters', data)
        self.assertIn('calibrated_decision_thresholds', data)
        self.assertIn('precautions', data)
        self.assertIn('actions', data)
        self.assertIn('confidence_score', data)

        # Verify all 5 disasters are present
        disasters = ['flood', 'cyclone', 'fire', 'landslide', 'drought']
        for d in disasters:
            self.assertIn(d, data['predictions'])
            self.assertIn(d, data['probabilities'])
            self.assertIn(d, data['risk_levels'])
            self.assertIn(d, data['predicted_disasters'])
            
            # Probability between 0 and 1
            prob = data['probabilities'][d]
            self.assertGreaterEqual(prob, 0.0)
            self.assertLessEqual(prob, 1.0)

            # Integer percentage between 0 and 100
            pct = data['predictions'][d]
            self.assertGreaterEqual(pct, 0)
            self.assertLessEqual(pct, 100)

            # Valid risk level string
            self.assertIn(data['risk_levels'][d], ['Low', 'Moderate', 'High', 'Critical'])

    def test_c_valid_predict_7day_sequence(self):
        """Test POST /predict with explicit 7-day historical sequence."""
        sequence = []
        for day_idx in range(1, 8):
            sequence.append({
                "day": day_idx,
                "month": 7,
                "temperature": 28.0 + (day_idx * 0.5),
                "humidity": 75.0,
                "rainfall": 10.0 * day_idx, # escalating rain
                "wind_speed": 15.0,
                "pressure": 1005.0 - (day_idx * 1.5) # dropping pressure
            })

        payload = {
            "latitude": 12.5245,
            "longitude": 73.2729,
            "elevation": 200.0,
            "slope": 12.0,
            "sequence": sequence
        }
        res = self.client.post('/predict', data=json.dumps(payload), content_type='application/json')
        self.assertEqual(res.status_code, 200)
        data = res.get_json()
        self.assertTrue(data['success'])
        self.assertEqual(len(data['predictions']), 5)

    def test_d_invalid_requests_error_handling(self):
        """Test error handling on invalid requests."""
        # 1. Missing body
        res = self.client.post('/predict', data="", content_type='application/json')
        self.assertEqual(res.status_code, 400)

        # 2. Missing coordinates
        res = self.client.post('/predict', data=json.dumps({"temperature": 25.0}), content_type='application/json')
        self.assertEqual(res.status_code, 400)
        self.assertIn("Missing required coordinate fields", res.get_json()['message'])

        # 3. Invalid latitude range
        res = self.client.post('/predict', data=json.dumps({"latitude": 95.0, "longitude": 75.0}), content_type='application/json')
        self.assertEqual(res.status_code, 400)
        self.assertIn("out of valid range", res.get_json()['message'])

        # 4. Non-numeric coordinates
        res = self.client.post('/predict', data=json.dumps({"latitude": "invalid", "longitude": 75.0}), content_type='application/json')
        self.assertEqual(res.status_code, 400)
        self.assertIn("must be valid numerical values", res.get_json()['message'])

    def test_e_dataset_preview(self):
        """Test GET /dataset/preview."""
        res = self.client.get('/dataset/preview')
        self.assertEqual(res.status_code, 200)
        data = res.get_json()
        self.assertTrue(data['success'])
        self.assertEqual(len(data['preview']), 10)
        self.assertEqual(data['total_records'], 10950)

    def test_f_repeated_requests_stability(self):
        """Test stability under repeated rapid requests."""
        payload = {"latitude": 28.53, "longitude": 76.44, "temperature": 32.0, "humidity": 45.0}
        for _ in range(10):
            res = self.client.post('/predict', data=json.dumps(payload), content_type='application/json')
            self.assertEqual(res.status_code, 200)
            data = res.get_json()
            self.assertTrue(data['success'])

if __name__ == '__main__':
    unittest.main()
