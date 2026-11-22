package com.reliefsync.api.services;

import com.corundumstudio.socketio.AckRequest;
import com.corundumstudio.socketio.SocketIOClient;
import com.corundumstudio.socketio.SocketIOServer;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.UserRepository;
import jakarta.annotation.PostConstruct;
import jakarta.annotation.PreDestroy;
import lombok.Data;
import org.springframework.stereotype.Service;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.Map;

@Service
public class SocketIOService {

    private final SocketIOServer server;
    private final UserRepository userRepository;

    public SocketIOService(SocketIOServer server, UserRepository userRepository) {
        this.server = server;
        this.userRepository = userRepository;
    }

    @PostConstruct
    public void startServer() {
        // Register connection listeners
        server.addConnectListener(client -> {
            System.out.println("🔌 Client connected: " + client.getSessionId());
        });

        server.addDisconnectListener(client -> {
            System.out.println("🔌 Client disconnected: " + client.getSessionId());
        });

        // Register custom event listeners
        server.addEventListener("join", Long.class, (client, userId, ackSender) -> {
            client.joinRoom("user_" + userId);
            // Store userId on client session for reference
            client.set("userId", userId);
            try {
                userRepository.findById(userId).ifPresent(u -> {
                    if (u.getRole() != null) {
                        client.joinRoom("role_" + u.getRole().toLowerCase());
                    }
                });
            } catch (Exception ignored) {}
            System.out.println("👤 User " + userId + " joined room: user_" + userId);
        });

        server.addEventListener("location_update", LocationData.class, (client, data, ackSender) -> {
            if (data.getUserId() == null || data.getLatitude() == null || data.getLongitude() == null) {
                return;
            }

            try {
                // 1. Update coordinates in DB
                userRepository.findById(data.getUserId()).ifPresent(user -> {
                    user.setLatitude(data.getLatitude());
                    user.setLongitude(data.getLongitude());
                    userRepository.save(user);
                    
                    // If volunteer is not available, remove location from maps
                    if ("volunteer".equalsIgnoreCase(user.getRole()) && (user.getIsAvailable() == null || user.getIsAvailable() != 1)) {
                        server.getBroadcastOperations().sendEvent("user_location_removed", Map.of("userId", user.getId()));
                        return;
                    }
                    
                    // 2. Broadcast location update to everyone else
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("userId", user.getId());
                    payload.put("name", user.getName());
                    payload.put("role", user.getRole());
                    payload.put("latitude", data.getLatitude());
                    payload.put("longitude", data.getLongitude());
                    payload.put("timestamp", LocalDateTime.now().toString());

                    server.getBroadcastOperations().sendEvent("user_location_updated", payload);
                });
            } catch (Exception e) {
                System.err.println("[Socket] Location update error: " + e.getMessage());
            }
        });

        server.start();
        System.out.println("🚀 Netty-Socket.io Server running on port " + server.getConfiguration().getPort());
    }

    @PreDestroy
    public void stopServer() {
        if (server != null) {
            server.stop();
            System.out.println("🔌 Netty-Socket.io Server stopped");
        }
    }

    // Helper: Send events to user-specific rooms
    public void sendToUser(Long userId, String event, Object data) {
        server.getRoomOperations("user_" + userId).sendEvent(event, data);
    }

    // Helper: Send events to all users with a specific role
    public void sendToRole(String role, String event, Object data) {
        if (role != null) {
            server.getRoomOperations("role_" + role.toLowerCase()).sendEvent(event, data);
        }
    }

    // Helper: Broadcast to everyone
    public void broadcast(String event, Object data) {
        server.getBroadcastOperations().sendEvent(event, data);
    }

    // Helper: Nested class for location update payload
    @Data
    public static class LocationData {
        private Long userId;
        private Double latitude;
        private Double longitude;
    }
}
