package com.reliefsync.api.controllers;

import com.reliefsync.api.models.Notification;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.NotificationRepository;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.util.List;
import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/notifications")
public class NotificationController {

    private final NotificationRepository notificationRepository;

    public NotificationController(NotificationRepository notificationRepository) {
        this.notificationRepository = notificationRepository;
    }

    @GetMapping
    public ResponseEntity<?> getNotifications(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<Notification> notifications = notificationRepository.findByUserIdOrderByCreatedAtDesc(user.getId());
        return ResponseEntity.ok(Map.of("success", true, "notifications", notifications));
    }

    @PatchMapping("/read-all")
    public ResponseEntity<?> markAllRead(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<Notification> notifications = notificationRepository.findByUserIdOrderByCreatedAtDesc(user.getId());
        for (Notification notification : notifications) {
            if (notification.getReadStatus() == 0) {
                notification.setReadStatus(1);
                notificationRepository.save(notification);
            }
        }

        return ResponseEntity.ok(Map.of("success", true, "message", "All notifications marked as read"));
    }

    @PatchMapping("/{id}/read")
    public ResponseEntity<?> markRead(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        Optional<Notification> notificationOpt = notificationRepository.findById(id);
        if (notificationOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Notification not found"));
        }

        Notification notification = notificationOpt.get();
        if (!notification.getUserId().equals(user.getId())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied"));
        }

        notification.setReadStatus(1);
        notificationRepository.save(notification);

        return ResponseEntity.ok(Map.of("success", true, "notification", notification));
    }
}
