package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "disasters")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Disaster {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String name;

    @Column(nullable = false)
    private String type; // 'Flood', 'Earthquake', 'Cyclone', 'Fire', etc.

    @Column(nullable = false)
    private String severity = "Medium"; // 'Low', 'Medium', 'High', 'Critical'

    private String description;

    @Column(nullable = false)
    private Double latitude;

    @Column(nullable = false)
    private Double longitude;

    @Column(name = "radius_km", nullable = false)
    private Integer radiusKm = 100;

    @Column(nullable = false)
    private String status = "Active"; // 'Active', 'Closed'

    @Column(name = "created_by")
    private Long createdBy;

    @Column(name = "created_at")
    private String createdAt;

    @Column(name = "updated_at")
    private String updatedAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
        if (updatedAt == null) {
            updatedAt = LocalDateTime.now().toString();
        }
    }

    @PreUpdate
    protected void onUpdate() {
        updatedAt = LocalDateTime.now().toString();
    }
}
