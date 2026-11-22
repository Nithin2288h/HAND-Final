package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "notifications")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Notification {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "user_id", nullable = false)
    private Long userId;

    @Column(name = "disaster_id")
    private Long disasterId;

    @Column(nullable = false)
    private String type = "disaster_alert";

    @Column(nullable = false)
    private String message;

    @Column(name = "read_status")
    private Integer readStatus = 0;

    @Column(name = "created_at")
    private String createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
    }
}
