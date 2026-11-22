package com.reliefsync.api.models;

import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.persistence.*;
import lombok.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "messages")
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Message {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @JsonProperty("id")
    private Long id;

    @Column(name = "sender_id", nullable = false)
    @JsonProperty("sender_id")
    private Long senderId;

    @Column(name = "sender_name")
    @JsonProperty("sender_name")
    private String senderName;

    @Column(name = "sender_role")
    @JsonProperty("sender_role")
    private String senderRole;

    @Column(nullable = false)
    @JsonProperty("message")
    private String message;

    @JsonProperty("room")
    private String room = "global";

    @Column(name = "created_at")
    @JsonProperty("created_at")
    private String createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now().toString();
        }
    }
}
