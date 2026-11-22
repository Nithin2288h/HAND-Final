package com.reliefsync.api.controllers;

import com.reliefsync.api.models.Disaster;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.DisasterRepository;
import com.reliefsync.api.repositories.HelpRequestRepository;
import com.reliefsync.api.repositories.ResourceRepository;
import com.reliefsync.api.repositories.UserRepository;
import com.reliefsync.api.services.AlertNotificationService;
import com.reliefsync.api.services.SocketIOService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.util.HashMap;
import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/disasters")
public class DisasterController {

    private final DisasterRepository disasterRepository;
    private final UserRepository userRepository;
    private final HelpRequestRepository helpRequestRepository;
    private final ResourceRepository resourceRepository;
    private final AlertNotificationService alertNotificationService;
    private final SocketIOService socketIOService;

    public DisasterController(DisasterRepository disasterRepository,
                              UserRepository userRepository,
                              HelpRequestRepository helpRequestRepository,
                              ResourceRepository resourceRepository,
                              AlertNotificationService alertNotificationService,
                              SocketIOService socketIOService) {
        this.disasterRepository = disasterRepository;
        this.userRepository = userRepository;
        this.helpRequestRepository = helpRequestRepository;
        this.resourceRepository = resourceRepository;
        this.alertNotificationService = alertNotificationService;
        this.socketIOService = socketIOService;
    }

    @GetMapping("/stats")
    public ResponseEntity<?> getStats(HttpServletRequest request) {
        try {
            long activeDisasters = disasterRepository.countByStatus("Active");
            long totalDisasters = disasterRepository.count();
            long pendingRequests = helpRequestRepository.countByStatus("Pending");
            long totalResources = resourceRepository.sumQuantityByStatus("Available");
            long totalUsers = userRepository.count();
            
            // Count volunteers who are eligible
            long totalVolunteers = userRepository.findByRole("volunteer").stream()
                    .filter(u -> "Eligible".equals(u.getEligibilityStatus()))
                    .count();

            Map<String, Object> stats = new HashMap<>();
            stats.put("activeDisasters", activeDisasters);
            stats.put("totalDisasters", totalDisasters);
            stats.put("pendingRequests", pendingRequests);
            stats.put("totalResources", totalResources);
            stats.put("totalUsers", totalUsers);
            stats.put("totalVolunteers", totalVolunteers);

            return ResponseEntity.ok(Map.of("success", true, "stats", stats));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Server error: " + e.getMessage()));
        }
    }

    @GetMapping
    public ResponseEntity<?> getDisasters(
            @RequestParam(required = false) String status,
            @RequestParam(defaultValue = "1") int page,
            @RequestParam(defaultValue = "20") int limit) {

        try {
            Pageable pageable = PageRequest.of(page - 1, limit, Sort.by("createdAt").descending());
            Page<Disaster> disasterPage;
            
            if (status != null && !status.isBlank()) {
                disasterPage = disasterRepository.findByStatus(status, pageable);
            } else {
                disasterPage = disasterRepository.findAll(pageable);
            }

            Map<String, Object> body = new HashMap<>();
            body.put("success", true);
            body.put("disasters", disasterPage.getContent());
            body.put("total", disasterPage.getTotalElements());
            body.put("page", page);
            body.put("totalPages", disasterPage.getTotalPages());

            return ResponseEntity.ok(body);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Server error: " + e.getMessage()));
        }
    }

    @GetMapping("/{id}")
    public ResponseEntity<?> getDisasterById(@PathVariable Long id) {
        Optional<Disaster> disasterOpt = disasterRepository.findById(id);
        if (disasterOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Disaster not found"));
        }
        return ResponseEntity.ok(Map.of("success", true, "disaster", disasterOpt.get()));
    }

    @PostMapping
    public ResponseEntity<?> createDisaster(HttpServletRequest request, @Valid @RequestBody DisasterRequest req) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Required role: admin"));
        }

        Disaster disaster = Disaster.builder()
                .name(req.getName())
                .type(req.getType())
                .severity(req.getSeverity() != null ? req.getSeverity() : "Medium")
                .description(req.getDescription())
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .radiusKm(req.getRadiusKm() != null ? req.getRadiusKm() : 100)
                .status("Active")
                .createdBy(user.getId())
                .build();

        Disaster savedDisaster = disasterRepository.save(disaster);

        // Notify matching users in background
        int notifiedCount = alertNotificationService.sendDisasterAlerts(savedDisaster);

        // Broadcast to socket clients
        socketIOService.broadcast("disaster_created", Map.of(
                "disaster", savedDisaster,
                "notifiedCount", notifiedCount
        ));

        Map<String, Object> body = new HashMap<>();
        body.put("success", true);
        body.put("message", String.format("Disaster created. %d users notified within %d km.", notifiedCount, savedDisaster.getRadiusKm()));
        body.put("disaster", savedDisaster);
        body.put("notifiedCount", notifiedCount);

        return ResponseEntity.status(HttpStatus.CREATED).body(body);
    }

    @PutMapping("/{id}")
    public ResponseEntity<?> updateDisaster(HttpServletRequest request, @PathVariable Long id, @RequestBody DisasterRequest req) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied."));
        }

        Optional<Disaster> disasterOpt = disasterRepository.findById(id);
        if (disasterOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Disaster not found"));
        }

        Disaster disaster = disasterOpt.get();
        if (req.getName() != null) disaster.setName(req.getName());
        if (req.getType() != null) disaster.setType(req.getType());
        if (req.getSeverity() != null) disaster.setSeverity(req.getSeverity());
        if (req.getDescription() != null) disaster.setDescription(req.getDescription());
        if (req.getLatitude() != null) disaster.setLatitude(req.getLatitude());
        if (req.getLongitude() != null) disaster.setLongitude(req.getLongitude());
        if (req.getRadiusKm() != null) disaster.setRadiusKm(req.getRadiusKm());

        Disaster updatedDisaster = disasterRepository.save(disaster);
        return ResponseEntity.ok(Map.of("success", true, "disaster", updatedDisaster));
    }

    @PatchMapping("/{id}/status")
    public ResponseEntity<?> updateDisasterStatus(HttpServletRequest request, @PathVariable Long id, @RequestBody Map<String, String> body) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied."));
        }

        String status = body.get("status");
        if (status == null || (!status.equals("Active") && !status.equals("Closed"))) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "Valid status is required"));
        }

        Optional<Disaster> disasterOpt = disasterRepository.findById(id);
        if (disasterOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Disaster not found"));
        }

        Disaster disaster = disasterOpt.get();
        String oldStatus = disaster.getStatus();
        disaster.setStatus(status);
        Disaster updatedDisaster = disasterRepository.save(disaster);

        int notifiedCount = 0;
        // When an existing disaster is turned on / set to "Active", notify users within radius
        if ("Active".equalsIgnoreCase(status)) {
            notifiedCount = alertNotificationService.sendDisasterAlerts(updatedDisaster);
        }

        // Broadcast update via socket
        socketIOService.broadcast("disaster_updated", Map.of(
                "disaster", updatedDisaster,
                "notifiedCount", notifiedCount
        ));

        return ResponseEntity.ok(Map.of(
                "success", true,
                "disaster", updatedDisaster,
                "notifiedCount", notifiedCount,
                "message", String.format("Disaster status updated to %s. %d users notified.", status, notifiedCount)
        ));
    }

    // DTOs
    @Data
    public static class DisasterRequest {
        @NotBlank(message = "Name required")
        private String name;

        @NotBlank(message = "Type required")
        private String type; // 'Flood', 'Earthquake', etc.

        private String severity;
        private String description;

        @NotNull(message = "Latitude required")
        private Double latitude;

        @NotNull(message = "Longitude required")
        private Double longitude;

        private Integer radiusKm;
    }
}
