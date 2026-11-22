package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "users")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class User {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String name;

    @Column(nullable = false, unique = true)
    private String email;

    @Column(nullable = false)
    private String password;

    @Column(nullable = false)
    private String role; // 'admin', 'ngo', 'volunteer', 'citizen'

    private Double latitude;
    private Double longitude;
    private String phone;
    private String organization;
    private Integer age;

    @Builder.Default
    @Column(name = "is_available")
    private Integer isAvailable = 1;

    @Column(name = "created_at")
    private String createdAt;

    @Column(name = "fcm_token")
    private String fcmToken;

    @Column(name = "emergency_contact")
    private String emergencyContact;

    private String city;

    @Column(name = "blood_group")
    private String bloodGroup;

    @Column(name = "fitness_level")
    private String fitnessLevel;

    @Builder.Default
    @Column(name = "can_lift_heavy")
    private Integer canLiftHeavy = 0;

    @Builder.Default
    @Column(name = "is_first_aid_trained")
    private Integer isFirstAidTrained = 0;

    @Builder.Default
    @Column(name = "available_emergency")
    private Integer availableEmergency = 0;

    @Builder.Default
    @Column(name = "medical_conditions")
    private Integer medicalConditions = 0;

    @Column(name = "medical_description")
    private String medicalDescription;

    @Builder.Default
    @Column(name = "has_completed_test")
    private Integer hasCompletedTest = 0;

    @Builder.Default
    @Column(name = "eligibility_status")
    private String eligibilityStatus = "Eligible";

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
    }
}
