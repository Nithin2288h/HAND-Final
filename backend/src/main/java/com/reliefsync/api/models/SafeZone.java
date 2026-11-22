package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "safe_zones")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class SafeZone {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String name;

    @Column(nullable = false)
    private Double latitude;

    @Column(nullable = false)
    private Double longitude;

    private String type = "Safe Zone";
    private Integer capacity = 0;
    private String contact;

    @Column(name = "is_active")
    private Integer isActive = 1;

    @Column(name = "created_at")
    private String createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
    }
}
