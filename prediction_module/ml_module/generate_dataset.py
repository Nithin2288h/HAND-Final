import pandas as pd
import numpy as np
import os

def generate_synthetic_data(num_samples=2000):
    np.random.seed(42)
    
    # We will generate data for 10 specific locations over 200 days each (2000 total samples)
    num_locations = 10
    days_per_location = num_samples // num_locations
    
    # 10 distinct regions (India-like coordinates)
    loc_lats = np.random.uniform(8.0, 37.0, num_locations)
    loc_lons = np.random.uniform(68.0, 97.0, num_locations)
    # Elevation: higher near north (Himalayas), lower near coast/plains
    loc_elevations = np.random.uniform(50.0, 2500.0, num_locations)
    # Slopes: degrees (0 to 40)
    loc_slopes = np.random.uniform(1.0, 35.0, num_locations)
    
    data_list = []
    for loc_idx in range(num_locations):
        lat = loc_lats[loc_idx]
        lon = loc_lons[loc_idx]
        elev = loc_elevations[loc_idx]
        slope = loc_slopes[loc_idx]
        
        # Starting weather variables
        temp = np.random.uniform(20.0, 35.0)
        humidity = np.random.uniform(40.0, 80.0)
        pressure = np.random.uniform(990.0, 1010.0)
        
        for day in range(1, days_per_location + 1):
            # Month: cycle through 12 months sequentially over 200 days
            month = ((day // 17) % 12) + 1
            
            # Season mapping
            if month in [5, 6, 7, 8]:
                season = 'Monsoon'
            elif month in [3, 4]:
                season = 'Summer'
            elif month in [9, 10]:
                season = 'Autumn'
            else:
                season = 'Winter'
                
            # Weather variables with daily auto-regressive fluctuation
            temp = np.clip(temp + np.random.normal(0, 1.5), 5.0, 48.0)
            humidity = np.clip(humidity + np.random.normal(0, 5.0), 10.0, 100.0)
            pressure = np.clip(pressure + np.random.normal(0, 2.0), 950.0, 1025.0)
            
            # Rainfall: higher probability in Monsoon
            rain_scale = 80.0 if season == 'Monsoon' else 12.0
            if np.random.rand() < (0.75 if season == 'Monsoon' else 0.15):
                rainfall = np.random.exponential(scale=rain_scale)
            else:
                rainfall = 0.0
                
            # Wind speed: higher if low pressure
            base_wind = 10.0
            if pressure < 990:
                base_wind += (990 - pressure) * 4.5
            wind_speed = np.clip(base_wind + np.random.exponential(scale=12.0), 0.0, 150.0)
            
            # Initialize targets
            flood = 0
            cyclone = 0
            fire = 0
            landslide = 0
            drought = 0
            
            # Flood: high rainfall (>80mm) AND low elevation (<500m) AND low slope (<8 deg)
            # Or extreme rainfall (>120mm) as backup
            if (rainfall > 80.0 and elev < 600.0 and slope < 8.0) or (rainfall > 120.0):
                flood = 1 if np.random.rand() < 0.90 else 0
            elif rainfall > 50.0 and elev < 1000.0:
                flood = 1 if np.random.rand() < 0.25 else 0
                
            # Cyclone: high wind speed (>75 km/h) AND low pressure (<995 hPa)
            if wind_speed > 75.0 and pressure < 995.0:
                cyclone = 1 if np.random.rand() < 0.85 else 0
            elif wind_speed > 50.0:
                cyclone = 1 if np.random.rand() < 0.20 else 0
                
            # Fire: high temp (>35 C) AND dry (humidity < 30%) AND wind (>20 km/h)
            if temp > 35.0 and humidity < 30.0 and wind_speed > 20.0:
                fire = 1 if np.random.rand() < 0.90 else 0
            elif temp > 28.0 and humidity < 40.0:
                fire = 1 if np.random.rand() < 0.25 else 0
                
            # Landslide: steep terrain (slope > 18 deg) AND high rainfall (>90mm)
            if slope > 18.0 and rainfall > 90.0:
                landslide = 1 if np.random.rand() < 0.85 else 0
            elif slope > 12.0 and rainfall > 60.0:
                landslide = 1 if np.random.rand() < 0.20 else 0
                
            # Drought: high temp (>32 C) AND low humidity (<30%) AND no rain (rainfall < 2mm)
            if temp > 32.0 and humidity < 30.0 and rainfall < 2.0:
                drought = 1 if np.random.rand() < 0.80 else 0
            elif temp > 25.0 and rainfall < 1.0:
                drought = 1 if np.random.rand() < 0.25 else 0
                
            data_list.append({
                'latitude': lat,
                'longitude': lon,
                'day': day,
                'month': month,
                'season': season,
                'temperature': temp,
                'humidity': humidity,
                'rainfall': rainfall,
                'wind_speed': wind_speed,
                'pressure': pressure,
                'elevation': elev,
                'slope': slope,
                'flood': flood,
                'cyclone': cyclone,
                'fire': fire,
                'landslide': landslide,
                'drought': drought
            })
            
    df = pd.DataFrame(data_list)
    
    # Save directory check
    os.makedirs('prediction_module/ml_module/data', exist_ok=True)
    df.to_csv('prediction_module/ml_module/data/disaster_dataset.csv', index=False)
    print(f"Dataset generated successfully with {len(df)} samples across {num_locations} locations.")

if __name__ == '__main__':
    generate_synthetic_data()
