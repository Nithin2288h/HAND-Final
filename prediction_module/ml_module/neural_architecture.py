import torch
import torch.nn as nn
import torch.nn.functional as F

class TemporalAttention(nn.Module):
    """
    Computes attention weights over the sequence of GRU/LSTM hidden states.
    Produces a single context vector representing the most critical time steps.
    """
    def __init__(self, hidden_dim):
        super(TemporalAttention, self).__init__()
        self.attn_proj = nn.Linear(hidden_dim, hidden_dim)
        self.attn_vec = nn.Linear(hidden_dim, 1, bias=False)

    def forward(self, hidden_states):
        # hidden_states: (batch_size, seq_len, hidden_dim)
        score = torch.tanh(self.attn_proj(hidden_states))  # (batch_size, seq_len, hidden_dim)
        attn_logits = self.attn_vec(score)                # (batch_size, seq_len, 1)
        attn_weights = F.softmax(attn_logits, dim=1)      # (batch_size, seq_len, 1)
        
        # Weighted sum: context vector
        context = torch.sum(attn_weights * hidden_states, dim=1) # (batch_size, hidden_dim)
        return context, attn_weights.squeeze(-1)


class AttentionGRUDisasterModel(nn.Module):
    """
    Attention-based Unidirectional GRU Spatiotemporal Multi-Label Disaster Prediction Model.
    - Encodes 7-day temporal weather sequence using a causal Unidirectional GRU.
    - Applies Temporal Attention to highlight critical days leading up to disasters.
    - Fuses temporal context with static geographic features (lat, lon, elevation, slope).
    - Multi-label classification head with Sigmoid activation for 5 disaster risks.
    """
    def __init__(self, temporal_dim=13, static_dim=4, hidden_size=64, num_classes=5, dropout_rate=0.25):
        super(AttentionGRUDisasterModel, self).__init__()
        self.model_name = "attention_gru_multilabel"
        self.temporal_dim = temporal_dim
        self.static_dim = static_dim
        self.hidden_size = hidden_size
        self.num_classes = num_classes

        # 1. Unidirectional GRU for temporal sequence (causal)
        self.gru = nn.GRU(
            input_size=temporal_dim,
            hidden_size=hidden_size,
            num_layers=1,
            batch_first=True,
            bidirectional=False
        )

        # 2. Temporal Attention Layer
        self.attention = TemporalAttention(hidden_dim=hidden_size)

        # 3. Static Geographic Feature Processor
        self.static_encoder = nn.Sequential(
            nn.Linear(static_dim, 16),
            nn.ReLU()
        )

        # 4. Multi-Label Classification Head
        fusion_dim = hidden_size + 16
        self.classifier = nn.Sequential(
            nn.Linear(fusion_dim, 32),
            nn.ReLU(),
            nn.Dropout(dropout_rate),
            nn.Linear(32, num_classes)
        )

    def forward(self, x_seq, x_static):
        """
        x_seq: (batch_size, 7, temporal_dim)
        x_static: (batch_size, static_dim)
        """
        # GRU outputs: (batch_size, seq_len, hidden_size)
        gru_out, _ = self.gru(x_seq)
        
        # Context vector from attention: (batch_size, hidden_size), weights: (batch_size, seq_len)
        context, attn_weights = self.attention(gru_out)
        
        # Static feature encoding: (batch_size, 16)
        static_feats = self.static_encoder(x_static)
        
        # Fusion
        fused = torch.cat([context, static_feats], dim=1) # (batch_size, hidden_size + 16)
        
        # Raw logits for BCEWithLogitsLoss
        logits = self.classifier(fused)
        return logits, attn_weights

    def predict_proba(self, x_seq, x_static):
        self.eval()
        with torch.no_grad():
            logits, attn_weights = self.forward(x_seq, x_static)
            probs = torch.sigmoid(logits)
        return probs, attn_weights


class BaselineGRUModel(nn.Module):
    """Baseline standard GRU without attention (last hidden state)"""
    def __init__(self, temporal_dim=13, static_dim=4, hidden_size=64, num_classes=5, dropout_rate=0.25):
        super(BaselineGRUModel, self).__init__()
        self.model_name = "baseline_gru_multilabel"
        self.gru = nn.GRU(
            input_size=temporal_dim,
            hidden_size=hidden_size,
            num_layers=1,
            batch_first=True,
            bidirectional=False
        )
        self.static_encoder = nn.Sequential(
            nn.Linear(static_dim, 16),
            nn.ReLU()
        )
        self.classifier = nn.Sequential(
            nn.Linear(hidden_size + 16, 32),
            nn.ReLU(),
            nn.Dropout(dropout_rate),
            nn.Linear(32, num_classes)
        )

    def forward(self, x_seq, x_static):
        gru_out, _ = self.gru(x_seq)
        last_hidden = gru_out[:, -1, :] # Last time step
        static_feats = self.static_encoder(x_static)
        fused = torch.cat([last_hidden, static_feats], dim=1)
        logits = self.classifier(fused)
        return logits, None


class BaselineLSTMModel(nn.Module):
    """Baseline standard LSTM without attention"""
    def __init__(self, temporal_dim=13, static_dim=4, hidden_size=64, num_classes=5, dropout_rate=0.25):
        super(BaselineLSTMModel, self).__init__()
        self.model_name = "baseline_lstm_multilabel"
        self.lstm = nn.LSTM(
            input_size=temporal_dim,
            hidden_size=hidden_size,
            num_layers=1,
            batch_first=True,
            bidirectional=False
        )
        self.static_encoder = nn.Sequential(
            nn.Linear(static_dim, 16),
            nn.ReLU()
        )
        self.classifier = nn.Sequential(
            nn.Linear(hidden_size + 16, 32),
            nn.ReLU(),
            nn.Dropout(dropout_rate),
            nn.Linear(32, num_classes)
        )

    def forward(self, x_seq, x_static):
        lstm_out, _ = self.lstm(x_seq)
        last_hidden = lstm_out[:, -1, :]
        static_feats = self.static_encoder(x_static)
        fused = torch.cat([last_hidden, static_feats], dim=1)
        logits = self.classifier(fused)
        return logits, None
