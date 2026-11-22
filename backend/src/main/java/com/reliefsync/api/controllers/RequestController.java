package com.reliefsync.api.controllers;

import com.reliefsync.api.models.HelpRequest;
import com.reliefsync.api.models.Notification;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.HelpRequestRepository;
import com.reliefsync.api.repositories.NotificationRepository;
import com.reliefsync.api.repositories.UserRepository;
import com.reliefsync.api.services.SocketIOService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/requests")
public class RequestController {

    private final HelpRequestRepository requestRepository;
    private final SocketIOService socketIOService;
    private final UserRepository userRepository;
    private final NotificationRepository notificationRepository;

    public RequestController(
            HelpRequestRepository requestRepository,
            SocketIOService socketIOService,
            UserRepository userRepository,
            NotificationRepository notificationRepository) {
        this.requestRepository = requestRepository;
        this.socketIOService = socketIOService;
        this.userRepository = userRepository;
        this.notificationRepository = notificationRepository;
    }

    @GetMapping
    public ResponseEntity<?> getRequests(
            HttpServletRequest request,
            @RequestParam(name = "disaster_id", required = false) Long disasterId,
            @RequestParam(name = "status", required = false) String status) {

        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<HelpRequest> requests = requestRepository.findAll();

        if (disasterId != null) {
            requests = requests.stream()
                    .filter(r -> disasterId.equals(r.getDisasterId()))
                    .collect(Collectors.toList());
        }

        if (status != null && !status.isBlank()) {
            requests = requests.stream()
                    .filter(r -> status.equalsIgnoreCase(r.getStatus()))
                    .collect(Collectors.toList());
        }

        // Citizens only see their own requests; Responders see all
        if ("citizen".equalsIgnoreCase(user.getRole())) {
            requests = requests.stream()
                    .filter(r -> user.getId().equals(r.getCitizenId()))
                    .collect(Collectors.toList());
        }

        // Sort newest first
        requests.sort((a, b) -> (b.getId() != null && a.getId() != null) ? b.getId().compareTo(a.getId()) : 0);

        // Populate citizen details
        Map<Long, User> userCache = userRepository.findAll().stream()
                .collect(Collectors.toMap(User::getId, u -> u, (a, b) -> a));

        requests.forEach(r -> {
            User c = userCache.get(r.getCitizenId());
            if (c != null) {
                r.setCitizenName(c.getName());
                r.setCitizenPhone(c.getPhone());
            }
        });

        return ResponseEntity.ok(Map.of("success", true, "requests", requests));
    }

    @PostMapping
    public ResponseEntity<?> createRequest(HttpServletRequest request, @Valid @RequestBody HelpRequestDto req) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("citizen") && !user.getRole().equals("admin"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Required role: citizen or admin"));
        }

        HelpRequest helpRequest = HelpRequest.builder()
                .citizenId(user.getId())
                .disasterId(req.getDisasterId())
                .needType(req.getNeedType())
                .description(req.getDescription())
                .urgency(req.getUrgency() != null ? req.getUrgency() : "Medium")
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .status("Pending")
                .peopleCount(req.getPeopleCount() != null ? req.getPeopleCount() : 1)
                .build();

        HelpRequest savedRequest = requestRepository.save(helpRequest);
        savedRequest.setCitizenName(user.getName());
        savedRequest.setCitizenPhone(user.getPhone());

        // Prepare full payload
        Map<String, Object> alertPayload = new HashMap<>();
        alertPayload.put("type", "AID_REQUEST");
        alertPayload.put("requestId", savedRequest.getId());
        alertPayload.put("citizenId", user.getId());
        alertPayload.put("citizenName", user.getName());
        alertPayload.put("citizenPhone", user.getPhone());
        alertPayload.put("latitude", savedRequest.getLatitude());
        alertPayload.put("longitude", savedRequest.getLongitude());
        alertPayload.put("alert_type", "Need: " + savedRequest.getNeedType());
        alertPayload.put("message", (savedRequest.getDescription() != null && !savedRequest.getDescription().isBlank())
                ? savedRequest.getDescription()
                : "Requested " + savedRequest.getNeedType() + " for " + savedRequest.getPeopleCount() + " person(s)");
        alertPayload.put("urgency", savedRequest.getUrgency());
        alertPayload.put("people_count", savedRequest.getPeopleCount());
        alertPayload.put("timestamp", LocalDateTime.now().toString());

        // Notify all NGOs, Volunteers, and Admins via DB Notifications & Sockets
        List<User> responders = userRepository.findAll().stream()
                .filter(u -> !u.getId().equals(user.getId()))
                .filter(u -> "ngo".equalsIgnoreCase(u.getRole()) || "volunteer".equalsIgnoreCase(u.getRole()) || "admin".equalsIgnoreCase(u.getRole()))
                .toList();

        for (User r : responders) {
            try {
                notificationRepository.save(Notification.builder()
                        .userId(r.getId())
                        .type("AID_REQUEST")
                        .message("🚨 Aid Request from " + user.getName() + " (" + savedRequest.getNeedType() + "): " +
                                (savedRequest.getDescription() != null && !savedRequest.getDescription().isBlank() ? savedRequest.getDescription() : "Supplies needed"))
                        .readStatus(0)
                        .build());
            } catch (Exception ignored) {}

            socketIOService.sendToUser(r.getId(), "sos_alert", alertPayload);
            socketIOService.sendToUser(r.getId(), "citizen_request", alertPayload);
        }

        // Send targeted socket events ONLY to NGO, Volunteer, and Admin role rooms (Never broadcast to citizens)
        socketIOService.sendToRole("ngo", "citizen_request", alertPayload);
        socketIOService.sendToRole("volunteer", "citizen_request", alertPayload);
        socketIOService.sendToRole("ngo", "sos_alert", alertPayload);
        socketIOService.sendToRole("volunteer", "sos_alert", alertPayload);
        socketIOService.sendToRole("admin", "citizen_request", alertPayload);
        socketIOService.sendToRole("admin", "sos_alert", alertPayload);

        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("success", true, "request", savedRequest));
    }

    @PatchMapping("/{id}/status")
    public ResponseEntity<?> updateRequestStatus(HttpServletRequest request, @PathVariable Long id, @RequestBody Map<String, String> body) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("admin") && !user.getRole().equals("volunteer"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Required role: admin or volunteer"));
        }

        String status = body.get("status");
        if (status == null || status.isBlank()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "Valid status is required"));
        }

        Optional<HelpRequest> requestOpt = requestRepository.findById(id);
        if (requestOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Help request not found"));
        }

        HelpRequest helpRequest = requestOpt.get();
        helpRequest.setStatus(status);
        HelpRequest updatedRequest = requestRepository.save(helpRequest);

        // Notify citizen of request status change
        socketIOService.sendToUser(helpRequest.getCitizenId(), "request_updated", Map.of("request", updatedRequest));

        return ResponseEntity.ok(Map.of("success", true, "request", updatedRequest));
    }

    // DTO
    @Data
    public static class HelpRequestDto {
        @NotBlank(message = "need_type required")
        private String needType; // 'Food', 'Water', etc.

        private String description;
        private String urgency;

        @NotNull(message = "latitude required")
        private Double latitude;

        @NotNull(message = "longitude required")
        private Double longitude;

        private Integer peopleCount;
        private Long disasterId;
    }
}
