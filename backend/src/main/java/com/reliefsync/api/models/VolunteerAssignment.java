package com.reliefsync.api.models;

import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "volunteer_assignments")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class VolunteerAssignment {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "volunteer_id", nullable = false)
    private Long volunteerId;

    @Column(name = "request_id")
    private Long requestId;

    @Column(name = "emergency_request_id")
    private Long emergencyRequestId;

    @Column(name = "resource_id")
    private Long resourceId;

    @Column(name = "disaster_id")
    private Long disasterId;

    @Column(nullable = false)
    private String status = "Assigned"; // 'Assigned', 'In Progress', 'Completed', 'Cancelled'

    private String notes;

    @Column(name = "assigned_at")
    private String assignedAt;

    @Column(name = "completed_at")
    private String completedAt;

    @PrePersist
    protected void onCreate() {
        if (assignedAt == null) {
            assignedAt = LocalDateTime.now().toString();
        }
    }
}
