package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "prediction_history")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class PredictionHistory {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "admin_id", nullable = false)
    private Long adminId;

    @Column(name = "admin_name")
    private String adminName;

    // Location fields
    private String country;
    private String state;
    private String district;
    private String city;
    
    @Column(nullable = false)
    private Double latitude;
    
    @Column(nullable = false)
    private Double longitude;

    // Weather inputs
    private Double temperature;
    private Double humidity;
    private Double rainfall;
    
    @Column(name = "wind_speed")
    private Double windSpeed;
    
    private Double pressure;
    private String season;
    private Integer month;

    // Predicted risk probabilities (percentages)
    @Column(name = "flood_prob")
    private Integer floodProb;

    @Column(name = "cyclone_prob")
    private Integer cycloneProb;

    @Column(name = "fire_prob")
    private Integer fireProb;

    @Column(name = "landslide_prob")
    private Integer landslideProb;

    @Column(name = "drought_prob")
    private Integer droughtProb;

    // Calculated risk levels ('Low', 'Moderate', 'High')
    @Column(name = "flood_risk")
    private String floodRisk;

    @Column(name = "cyclone_risk")
    private String cycloneRisk;

    @Column(name = "fire_risk")
    private String fireRisk;

    @Column(name = "landslide_risk")
    private String landslideRisk;

    @Column(name = "drought_risk")
    private String droughtRisk;

    // Meta details
    @Column(name = "confidence_score")
    private Integer confidenceScore;

    @Column(name = "created_at")
    private String createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
    }
}
