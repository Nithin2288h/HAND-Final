import pandas as pd
import numpy as np
import torch
from torch.utils.data import Dataset, DataLoader
from sklearn.preprocessing import StandardScaler
import os
import joblib
import json

DISASTERS = ['flood', 'cyclone', 'fire', 'landslide', 'drought']

DYNAMIC_FEATURES = [
    'temperature', 'humidity', 'rainfall', 'wind_speed', 'pressure',
    'sin_month', 'cos_month', 'sin_day_of_year', 'cos_day_of_year',
    'rainfall_sum_3d', 'rainfall_sum_7d', 'pressure_change_24h', 'temperature_trend_3d'
]

STATIC_FEATURES = [
    'latitude', 'longitude', 'elevation', 'slope'
]

class SpatiotemporalDataset(Dataset):
    def __init__(self, X_seq, X_static, y):
        self.X_seq = torch.tensor(X_seq, dtype=torch.float32)
        self.X_static = torch.tensor(X_static, dtype=torch.float32)
        self.y = torch.tensor(y, dtype=torch.float32)

    def __len__(self):
        return len(self.y)

    def __getitem__(self, idx):
        return self.X_seq[idx], self.X_static[idx], self.y[idx]


def engineer_features(df):
    """
    Computes cyclical temporal encodings and engineered meteorological trends
    grouped strictly by location to avoid data contamination.
    """
    df = df.copy()
    df.columns = [c.lower() for c in df.columns]

    # Cyclical temporal encoding (periodicity for seasons/calendar)
    df['sin_month'] = np.sin(2 * np.pi * df['month'] / 12.0)
    df['cos_month'] = np.cos(2 * np.pi * df['month'] / 12.0)
    df['sin_day_of_year'] = np.sin(2 * np.pi * df['day'] / 365.0)
    df['cos_day_of_year'] = np.cos(2 * np.pi * df['day'] / 365.0)

    # Sort strictly chronologically per location
    if 'year' in df.columns:
        df = df.sort_values(by=['latitude', 'longitude', 'year', 'day']).reset_index(drop=True)
    else:
        df = df.sort_values(by=['latitude', 'longitude', 'day']).reset_index(drop=True)

    # Calculate rolling temporal features grouped by location
    grp = df.groupby(['latitude', 'longitude'])
    df['rainfall_sum_3d'] = grp['rainfall'].transform(lambda x: x.rolling(3, min_periods=1).sum())
    df['rainfall_sum_7d'] = grp['rainfall'].transform(lambda x: x.rolling(7, min_periods=1).sum())
    df['pressure_change_24h'] = grp['pressure'].transform(lambda x: x.diff(1).fillna(0.0))
    df['temperature_trend_3d'] = grp['temperature'].transform(lambda x: x.diff(2).fillna(0.0))

    return df


def create_sliding_window_sequences(df_location, seq_len=7, horizon=1):
    """
    Creates sequences of length seq_len (days t-6 to t) predicting target at day t+horizon.
    Guarantees no future lookahead.
    """
    X_seq_list = []
    X_static_list = []
    y_list = []

    num_samples = len(df_location)
    dyn_data = df_location[DYNAMIC_FEATURES].values
    static_data = df_location[STATIC_FEATURES].values
    target_data = df_location[DISASTERS].values

    # Window from 0 to num_samples - seq_len - horizon + 1
    for i in range(num_samples - seq_len - horizon + 1):
        # Sequence input: from i to i + seq_len
        seq_slice = dyn_data[i : i + seq_len]
        # Static features from the final observation in the sequence (index i + seq_len - 1)
        static_slice = static_data[i + seq_len - 1]
        # Target: strictly day i + seq_len - 1 + horizon (t+horizon)
        target_slice = target_data[i + seq_len - 1 + horizon]

        X_seq_list.append(seq_slice)
        X_static_list.append(static_slice)
        y_list.append(target_slice)

    if not X_seq_list:
        return np.empty((0, seq_len, len(DYNAMIC_FEATURES))), np.empty((0, len(STATIC_FEATURES))), np.empty((0, len(DISASTERS)))

    return np.array(X_seq_list), np.array(X_static_list), np.array(y_list)


def prepare_spatiotemporal_data(csv_path, seq_len=7, horizon=1, train_ratio=0.70, val_ratio=0.15, scaler_save_path=None):
    """
    Loads dataset, engineers features, performs strict chronological train/val/test splitting,
    fits Scaler ONLY on train split, and builds sliding window datasets.
    """
    df_raw = pd.read_csv(csv_path)
    df = engineer_features(df_raw)

    train_seqs, train_statics, train_ys = [], [], []
    val_seqs, val_statics, val_ys = [], [], []
    test_seqs, test_statics, test_ys = [], [], []

    # Process each location chronologically
    locations = df[['latitude', 'longitude']].drop_duplicates().values

    for lat, lon in locations:
        loc_df = df[(df['latitude'] == lat) & (df['longitude'] == lon)].copy()
        n = len(loc_df)

        n_train = int(n * train_ratio)
        n_val = int(n * (train_ratio + val_ratio))

        train_loc_df = loc_df.iloc[:n_train].reset_index(drop=True)
        val_loc_df = loc_df.iloc[n_train:n_val].reset_index(drop=True)
        test_loc_df = loc_df.iloc[n_val:].reset_index(drop=True)

        X_seq_tr, X_stat_tr, y_tr = create_sliding_window_sequences(train_loc_df, seq_len, horizon)
        X_seq_val, X_stat_val, y_val = create_sliding_window_sequences(val_loc_df, seq_len, horizon)
        X_seq_te, X_stat_te, y_te = create_sliding_window_sequences(test_loc_df, seq_len, horizon)

        if len(y_tr) > 0:
            train_seqs.append(X_seq_tr)
            train_statics.append(X_stat_tr)
            train_ys.append(y_tr)

        if len(y_val) > 0:
            val_seqs.append(X_seq_val)
            val_statics.append(X_stat_val)
            val_ys.append(y_val)

        if len(y_te) > 0:
            test_seqs.append(X_seq_te)
            test_statics.append(X_stat_te)
            test_ys.append(y_te)

    # Concatenate all locations
    X_train_seq = np.concatenate(train_seqs, axis=0)
    X_train_stat = np.concatenate(train_statics, axis=0)
    y_train = np.concatenate(train_ys, axis=0)

    X_val_seq = np.concatenate(val_seqs, axis=0)
    X_val_stat = np.concatenate(val_statics, axis=0)
    y_val = np.concatenate(val_ys, axis=0)

    X_test_seq = np.concatenate(test_seqs, axis=0)
    X_test_stat = np.concatenate(test_statics, axis=0)
    y_test = np.concatenate(test_ys, axis=0)

    # Normalize: Fit Scalers ONLY on training data
    dyn_scaler = StandardScaler()
    stat_scaler = StandardScaler()

    # Reshape dynamic sequence to (N * seq_len, dyn_dim) for scaling
    N_tr, S, D_dyn = X_train_seq.shape
    X_train_seq_flat = X_train_seq.reshape(-1, D_dyn)
    dyn_scaler.fit(X_train_seq_flat)
    X_train_seq_scaled = dyn_scaler.transform(X_train_seq_flat).reshape(N_tr, S, D_dyn)

    stat_scaler.fit(X_train_stat)
    X_train_stat_scaled = stat_scaler.transform(X_train_stat)

    # Transform Validation
    N_val = len(X_val_seq)
    X_val_seq_scaled = dyn_scaler.transform(X_val_seq.reshape(-1, D_dyn)).reshape(N_val, S, D_dyn)
    X_val_stat_scaled = stat_scaler.transform(X_val_stat)

    # Transform Test
    N_te = len(X_test_seq)
    X_test_seq_scaled = dyn_scaler.transform(X_test_seq.reshape(-1, D_dyn)).reshape(N_te, S, D_dyn)
    X_test_stat_scaled = stat_scaler.transform(X_test_stat)

    if scaler_save_path:
        os.makedirs(os.path.dirname(scaler_save_path), exist_ok=True)
        scalers = {
            'dynamic_scaler': dyn_scaler,
            'static_scaler': stat_scaler,
            'dynamic_features': DYNAMIC_FEATURES,
            'static_features': STATIC_FEATURES,
            'seq_len': seq_len,
            'horizon': horizon,
            'disasters': DISASTERS
        }
        joblib.dump(scalers, scaler_save_path)

    return {
        'train': (X_train_seq_scaled, X_train_stat_scaled, y_train),
        'val': (X_val_seq_scaled, X_val_stat_scaled, y_val),
        'test': (X_test_seq_scaled, X_test_stat_scaled, y_test),
        'scalers': {'dynamic': dyn_scaler, 'static': stat_scaler}
    }
