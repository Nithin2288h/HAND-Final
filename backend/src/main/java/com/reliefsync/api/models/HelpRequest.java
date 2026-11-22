package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "requests")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class HelpRequest {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "citizen_id", nullable = false)
    private Long citizenId;

    @Column(name = "disaster_id")
    private Long disasterId;

    @Column(name = "need_type", nullable = false)
    private String needType; // 'Food', 'Water', 'Medical', 'Shelter', 'Rescue', 'Clothing', 'Other'

    private String description;

    @Column(nullable = false)
    private String urgency = "Medium"; // 'Low', 'Medium', 'High', 'Critical'

    @Column(nullable = false)
    private Double latitude;

    @Column(nullable = false)
    private Double longitude;

    @Column(nullable = false)
    private String status = "Pending"; // 'Pending', 'Assigned', 'In Progress', 'Completed', 'Cancelled'

    @Column(name = "people_count")
    private Integer peopleCount = 1;

    @Transient
    private String citizenName;

    @Transient
    private String citizenPhone;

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
