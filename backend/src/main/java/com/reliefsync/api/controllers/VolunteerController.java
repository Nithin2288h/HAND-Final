package com.reliefsync.api.controllers;

import com.reliefsync.api.models.EmergencyRequest;
import com.reliefsync.api.models.HelpRequest;
import com.reliefsync.api.models.User;
import com.reliefsync.api.models.VolunteerAssignment;
import com.reliefsync.api.repositories.EmergencyRequestRepository;
import com.reliefsync.api.repositories.HelpRequestRepository;
import com.reliefsync.api.repositories.UserRepository;
import com.reliefsync.api.repositories.VolunteerAssignmentRepository;
import com.reliefsync.api.services.SocketIOService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.time.LocalDateTime;
import java.util.*;

@RestController
@RequestMapping("/api/volunteers")
public class VolunteerController {

    private final UserRepository userRepository;
    private final VolunteerAssignmentRepository assignmentRepository;
    private final HelpRequestRepository requestRepository;
    private final EmergencyRequestRepository emergencyRequestRepository;
    private final SocketIOService socketIOService;

    public VolunteerController(UserRepository userRepository,
                               VolunteerAssignmentRepository assignmentRepository,
                               HelpRequestRepository requestRepository,
                               EmergencyRequestRepository emergencyRequestRepository,
                               SocketIOService socketIOService) {
        this.userRepository = userRepository;
        this.assignmentRepository = assignmentRepository;
        this.requestRepository = requestRepository;
        this.emergencyRequestRepository = emergencyRequestRepository;
        this.socketIOService = socketIOService;
    }

    @GetMapping
    public ResponseEntity<?> getVolunteers(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Admin required."));
        }

        List<User> volunteers = userRepository.findByRole("volunteer");
        volunteers.forEach(v -> v.setPassword(null)); // Hide password

        return ResponseEntity.ok(Map.of("success", true, "volunteers", volunteers));
    }

    @PatchMapping("/availability")
    public ResponseEntity<?> updateAvailability(HttpServletRequest request, @RequestBody Map<String, Boolean> body) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        Boolean isAvailable = body.get("is_available");
        if (isAvailable == null) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "is_available is required"));
        }

        user.setIsAvailable(isAvailable ? 1 : 0);
        User savedUser = userRepository.save(user);

        // Broadcast state changes dynamically to clients
        if (!isAvailable) {
            socketIOService.broadcast("user_location_removed", Map.of("userId", user.getId()));
        } else if (user.getLatitude() != null && user.getLongitude() != null) {
            socketIOService.broadcast("user_location_updated", Map.of(
                "userId", user.getId(),
                "name", user.getName(),
                "role", user.getRole(),
                "latitude", user.getLatitude(),
                "longitude", user.getLongitude(),
                "timestamp", LocalDateTime.now().toString()
            ));
        }

        return ResponseEntity.ok(Map.of("success", true, "message", "Availability updated", "is_available", isAvailable));
    }

    @GetMapping("/assignments")
    public ResponseEntity<?> getMyAssignments(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        List<VolunteerAssignment> assignments = assignmentRepository.findByVolunteerId(user.getId());
        List<Map<String, Object>> responseList = new ArrayList<>();

        for (VolunteerAssignment va : assignments) {
            if (va.getEmergencyRequestId() != null) {
                continue;
            }
            Map<String, Object> map = new HashMap<>();
            map.put("id", va.getId());
            map.put("volunteer_id", va.getVolunteerId());
            map.put("request_id", va.getRequestId());
            map.put("resource_id", va.getResourceId());
            map.put("disaster_id", va.getDisasterId());
            map.put("status", va.getStatus());
            map.put("notes", va.getNotes());
            map.put("assigned_at", va.getAssignedAt());
            map.put("completed_at", va.getCompletedAt());

            // Joint data from Requests
            requestRepository.findById(va.getRequestId()).ifPresent(req -> {
                map.put("need_type", req.getNeedType());
                map.put("description", req.getDescription());
                map.put("latitude", req.getLatitude());
                map.put("longitude", req.getLongitude());
                map.put("urgency", req.getUrgency());
            });

            responseList.add(map);
        }

        return ResponseEntity.ok(Map.of("success", true, "assignments", responseList));
    }

    @PatchMapping("/assignments/{id}/status")
    public ResponseEntity<?> updateAssignmentStatus(HttpServletRequest request, @PathVariable Long id, @RequestBody Map<String, String> body) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        String status = body.get("status");
        if (status == null || (!status.equals("In Progress") && !status.equals("Completed") && !status.equals("Cancelled"))) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "Valid assignment status is required"));
        }

        Optional<VolunteerAssignment> vaOpt = assignmentRepository.findById(id);
        if (vaOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Assignment not found"));
        }

        VolunteerAssignment va = vaOpt.get();
        if (!va.getVolunteerId().equals(user.getId())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Cannot modify another volunteer's assignment"));
        }

        // 1. Update assignment
        va.setStatus(status);
        if (status.equals("Completed")) {
            va.setCompletedAt(LocalDateTime.now().toString());
        } else {
            va.setCompletedAt(null);
        }
        VolunteerAssignment savedAssignment = assignmentRepository.save(va);

        // 2. Sync underlying request status
        String reqStatus = "Assigned";
        if (status.equals("Completed")) reqStatus = "Completed";
        if (status.equals("Cancelled")) reqStatus = "Pending"; // Returns back to pool!
        if (status.equals("In Progress")) reqStatus = "In Progress";

        Optional<HelpRequest> reqOpt = requestRepository.findById(va.getRequestId());
        if (reqOpt.isPresent()) {
            HelpRequest hr = reqOpt.get();
            hr.setStatus(reqStatus);
            HelpRequest savedReq = requestRepository.save(hr);

            // Notify citizen
            socketIOService.sendToUser(savedReq.getCitizenId(), "request_updated", Map.of("request", savedReq));
        }

        return ResponseEntity.ok(Map.of("success", true, "assignment", savedAssignment));
    }

    @PatchMapping("/profile")
    public ResponseEntity<?> updateProfile(HttpServletRequest request, @RequestBody Map<String, Object> body) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        if (body.containsKey("emergency_contact")) user.setEmergencyContact((String) body.get("emergency_contact"));
        if (body.containsKey("city")) user.setCity((String) body.get("city"));
        if (body.containsKey("blood_group")) user.setBloodGroup((String) body.get("blood_group"));
        if (body.containsKey("fitness_level")) user.setFitnessLevel((String) body.get("fitness_level"));
        if (body.containsKey("can_lift_heavy")) user.setCanLiftHeavy(parseIntegerOrBoolean(body.get("can_lift_heavy")));
        if (body.containsKey("is_first_aid_trained")) user.setIsFirstAidTrained(parseIntegerOrBoolean(body.get("is_first_aid_trained")));
        if (body.containsKey("available_emergency")) user.setAvailableEmergency(parseIntegerOrBoolean(body.get("available_emergency")));
        if (body.containsKey("medical_conditions")) user.setMedicalConditions(parseIntegerOrBoolean(body.get("medical_conditions")));
        if (body.containsKey("medical_description")) user.setMedicalDescription((String) body.get("medical_description"));

        user.setHasCompletedTest(1); // Profile completed

        User updatedUser = userRepository.save(user);
        updatedUser.setPassword(null);

        return ResponseEntity.ok(Map.of("success", true, "message", "Volunteer profile updated", "user", updatedUser));
    }

    private Integer parseIntegerOrBoolean(Object val) {
        if (val == null) return 0;
        if (val instanceof Boolean) {
            return (Boolean) val ? 1 : 0;
        }
        if (val instanceof Number) {
            return ((Number) val).intValue();
        }
        String str = val.toString().trim();
        if (str.equalsIgnoreCase("true") || str.equals("1")) return 1;
        return 0;
    }

    @GetMapping("/emergency-requests")
    public ResponseEntity<?> getEmergencyRequests(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("volunteer") && !user.getRole().equals("ngo") && !user.getRole().equals("admin"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer, NGO, or Admin required."));
        }

        List<EmergencyRequest> activeSos = emergencyRequestRepository.findAll().stream()
                .filter(er -> "Active".equalsIgnoreCase(er.getStatus()) || "Pending".equalsIgnoreCase(er.getStatus()))
                .sorted((a, b) -> b.getId().compareTo(a.getId()))
                .toList();

        List<Map<String, Object>> responseList = new ArrayList<>();

        for (EmergencyRequest er : activeSos) {
            // Check if ANY volunteer has accepted this request
            List<VolunteerAssignment> assignments = assignmentRepository.findByEmergencyRequestId(er.getId());
            boolean acceptedByOther = false;
            boolean acceptedByMe = false;
            boolean rejectedByMe = false;

            for (VolunteerAssignment va : assignments) {
                if ("Assigned".equalsIgnoreCase(va.getStatus()) || "Accepted".equalsIgnoreCase(va.getStatus()) || "In Progress".equalsIgnoreCase(va.getStatus()) || "Completed".equalsIgnoreCase(va.getStatus())) {
                    if (va.getVolunteerId().equals(user.getId())) {
                        acceptedByMe = true;
                    } else {
                        acceptedByOther = true;
                    }
                } else if ("Cancelled".equalsIgnoreCase(va.getStatus()) || "Rejected".equalsIgnoreCase(va.getStatus())) {
                    if (va.getVolunteerId().equals(user.getId())) {
                        rejectedByMe = true;
                    }
                }
            }

            // If it is accepted by another volunteer, do not show it to the current user!
            if (acceptedByOther && !acceptedByMe) {
                continue;
            }

            Map<String, Object> map = new HashMap<>();
            map.put("id", er.getId());
            map.put("citizen_id", er.getCitizenId());
            map.put("latitude", er.getLatitude());
            map.put("longitude", er.getLongitude());
            map.put("alert_type", er.getAlertType());
            map.put("message", er.getMessage());
            map.put("created_at", er.getCreatedAt());

            // Fetch citizen details
            userRepository.findById(er.getCitizenId()).ifPresent(citizen -> {
                map.put("citizen_name", citizen.getName());
                map.put("citizen_phone", citizen.getPhone());
            });

            String volunteerStatus = "Pending";
            if (acceptedByMe) {
                volunteerStatus = "Accepted";
            } else if (rejectedByMe) {
                volunteerStatus = "Rejected";
            }

            map.put("volunteer_status", volunteerStatus);

            if ("Accepted".equals(volunteerStatus)) {
                // Find nearest NGO
                userRepository.findAll().stream()
                        .filter(u -> "ngo".equalsIgnoreCase(u.getRole()))
                        .filter(u -> u.getLatitude() != null && u.getLongitude() != null)
                        .min(Comparator.comparingDouble(u -> haversine(er.getLatitude(), er.getLongitude(), u.getLatitude(), u.getLongitude())))
                        .ifPresent(ngo -> {
                            map.put("ngo_name", ngo.getName());
                            map.put("ngo_phone", ngo.getPhone());
                            map.put("ngo_latitude", ngo.getLatitude());
                            map.put("ngo_longitude", ngo.getLongitude());
                        });
            }

            responseList.add(map);
        }

        // Fetch standard HelpRequests as well
        List<HelpRequest> activeHelp = requestRepository.findAll().stream()
                .filter(hr -> "Pending".equalsIgnoreCase(hr.getStatus()) || "Assigned".equalsIgnoreCase(hr.getStatus()) || "In Progress".equalsIgnoreCase(hr.getStatus()))
                .sorted((a, b) -> b.getId().compareTo(a.getId()))
                .toList();

        for (HelpRequest hr : activeHelp) {
            List<VolunteerAssignment> assignments = assignmentRepository.findByRequestId(hr.getId());
            boolean acceptedByOther = false;
            boolean acceptedByMe = false;
            boolean rejectedByMe = false;

            for (VolunteerAssignment va : assignments) {
                if (va.getEmergencyRequestId() != null) continue; // skip emergency assignments
                if ("Assigned".equalsIgnoreCase(va.getStatus()) || "Accepted".equalsIgnoreCase(va.getStatus()) || "In Progress".equalsIgnoreCase(va.getStatus()) || "Completed".equalsIgnoreCase(va.getStatus())) {
                    if (va.getVolunteerId().equals(user.getId())) {
                        acceptedByMe = true;
                    } else {
                        acceptedByOther = true;
                    }
                } else if ("Cancelled".equalsIgnoreCase(va.getStatus()) || "Rejected".equalsIgnoreCase(va.getStatus())) {
                    if (va.getVolunteerId().equals(user.getId())) {
                        rejectedByMe = true;
                    }
                }
            }

            if (acceptedByOther && !acceptedByMe) {
                continue;
            }

            // If it is Completed and not accepted by me, we don't display it to this volunteer
            if ("Completed".equalsIgnoreCase(hr.getStatus()) && !acceptedByMe) {
                continue;
            }

            Map<String, Object> map = new HashMap<>();
            map.put("id", -hr.getId()); // Negative ID represents HelpRequest
            map.put("citizen_id", hr.getCitizenId());
            map.put("latitude", hr.getLatitude());
            map.put("longitude", hr.getLongitude());
            map.put("alert_type", "Need: " + hr.getNeedType());
            map.put("message", hr.getDescription() != null ? hr.getDescription() : "");
            map.put("created_at", hr.getCreatedAt());

            userRepository.findById(hr.getCitizenId()).ifPresent(citizen -> {
                map.put("citizen_name", citizen.getName());
                map.put("citizen_phone", citizen.getPhone());
            });

            String volunteerStatus = "Pending";
            if (acceptedByMe) {
                volunteerStatus = "Accepted";
            } else if (rejectedByMe) {
                volunteerStatus = "Rejected";
            }

            map.put("volunteer_status", volunteerStatus);

            if ("Accepted".equals(volunteerStatus)) {
                // Find nearest NGO
                userRepository.findAll().stream()
                        .filter(u -> "ngo".equalsIgnoreCase(u.getRole()))
                        .filter(u -> u.getLatitude() != null && u.getLongitude() != null)
                        .min(Comparator.comparingDouble(u -> haversine(hr.getLatitude(), hr.getLongitude(), u.getLatitude(), u.getLongitude())))
                        .ifPresent(ngo -> {
                            map.put("ngo_name", ngo.getName());
                            map.put("ngo_phone", ngo.getPhone());
                            map.put("ngo_latitude", ngo.getLatitude());
                            map.put("ngo_longitude", ngo.getLongitude());
                        });
            }

            responseList.add(map);
        }

        // Sort combined list descending by created_at
        responseList.sort((a, b) -> {
            String ca = String.valueOf(a.get("created_at"));
            String cb = String.valueOf(b.get("created_at"));
            return cb.compareTo(ca);
        });

        return ResponseEntity.ok(Map.of("success", true, "requests", responseList));
    }

    @PostMapping("/emergency-requests/{id}/accept")
    public ResponseEntity<?> acceptEmergencyRequest(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        if (id < 0) {
            Long helpRequestId = -id;
            Optional<HelpRequest> hrOpt = requestRepository.findById(helpRequestId);
            if (hrOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Help request not found"));
            }
            HelpRequest hr = hrOpt.get();
            hr.setStatus("Assigned");
            requestRepository.save(hr);

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndRequestId(user.getId(), hr.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(hr.getId())
                            .build());

            va.setStatus("Assigned");
            assignmentRepository.save(va);

            // Broadcast status change to citizen via socket
            socketIOService.sendToUser(hr.getCitizenId(), "request_updated", Map.of("request", hr));

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Help request accepted",
                "citizen_latitude", hr.getLatitude(),
                "citizen_longitude", hr.getLongitude()
            ));
        } else {
            Optional<EmergencyRequest> erOpt = emergencyRequestRepository.findById(id);
            if (erOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Emergency request not found"));
            }

            EmergencyRequest er = erOpt.get();

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndEmergencyRequestId(user.getId(), er.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(-er.getId()) // Satisfy SQLite UNIQUE(volunteer_id, request_id) and NOT NULL constraint
                            .emergencyRequestId(er.getId())
                            .build());

            va.setStatus("Assigned"); // SQLite Check constraint status IN ('Assigned', 'In Progress', 'Completed', 'Cancelled')
            assignmentRepository.save(va);

            Map<String, Object> ngoData = new HashMap<>();
            userRepository.findAll().stream()
                    .filter(u -> "ngo".equalsIgnoreCase(u.getRole()))
                    .filter(u -> u.getLatitude() != null && u.getLongitude() != null)
                    .min(Comparator.comparingDouble(u -> haversine(er.getLatitude(), er.getLongitude(), u.getLatitude(), u.getLongitude())))
                    .ifPresent(ngo -> {
                        ngoData.put("name", ngo.getName());
                        ngoData.put("phone", ngo.getPhone());
                        ngoData.put("latitude", ngo.getLatitude());
                        ngoData.put("longitude", ngo.getLongitude());
                    });

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Emergency request accepted",
                "citizen_latitude", er.getLatitude(),
                "citizen_longitude", er.getLongitude(),
                "nearest_ngo", ngoData
            ));
        }
    }

    @PostMapping("/emergency-requests/{id}/reject")
    public ResponseEntity<?> rejectEmergencyRequest(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        if (id < 0) {
            Long helpRequestId = -id;
            Optional<HelpRequest> hrOpt = requestRepository.findById(helpRequestId);
            if (hrOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Help request not found"));
            }
            HelpRequest hr = hrOpt.get();

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndRequestId(user.getId(), hr.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(hr.getId())
                            .build());

            va.setStatus("Cancelled"); // mark as Cancelled/Rejected for this volunteer
            assignmentRepository.save(va);

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Help request rejected"
            ));
        } else {
            Optional<EmergencyRequest> erOpt = emergencyRequestRepository.findById(id);
            if (erOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Emergency request not found"));
            }

            EmergencyRequest er = erOpt.get();

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndEmergencyRequestId(user.getId(), er.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(-er.getId()) // Satisfy SQLite UNIQUE(volunteer_id, request_id) and NOT NULL constraint
                            .emergencyRequestId(er.getId())
                            .build());

            va.setStatus("Cancelled"); // SQLite Check constraint status IN ('Assigned', 'In Progress', 'Completed', 'Cancelled')
            assignmentRepository.save(va);

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Emergency request rejected"
            ));
        }
    }

    @GetMapping("/scoreboard")
    public ResponseEntity<?> getScoreboard(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Login required."));
        }

        List<User> volunteers = userRepository.findByRole("volunteer");
        List<Map<String, Object>> scoreboard = new ArrayList<>();

        for (User v : volunteers) {
            List<VolunteerAssignment> assignments = assignmentRepository.findByVolunteerId(v.getId());
            long completedTasks = assignments.stream()
                    .filter(a -> "Completed".equalsIgnoreCase(a.getStatus()))
                    .count();

            // Calculate rating based on completed tasks
            double rating = 3.5 + (completedTasks * 0.2);
            if (rating > 5.0) rating = 5.0;
            rating = Math.round(rating * 10.0) / 10.0;

            Map<String, Object> map = new HashMap<>();
            map.put("id", v.getId());
            map.put("name", v.getName());
            map.put("isAvailable", v.getIsAvailable() == 1);
            map.put("tasksCompleted", completedTasks);
            map.put("rating", rating);
            scoreboard.add(map);
        }

        // Sort by tasksCompleted descending
        scoreboard.sort((a, b) -> Integer.compare(
                Integer.parseInt(String.valueOf(b.get("tasksCompleted"))),
                Integer.parseInt(String.valueOf(a.get("tasksCompleted")))
        ));

        return ResponseEntity.ok(Map.of("success", true, "scoreboard", scoreboard));
    }

    @PostMapping("/emergency-requests/{id}/complete")
    public ResponseEntity<?> completeEmergencyRequest(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        if (id < 0) {
            Long helpRequestId = -id;
            Optional<HelpRequest> hrOpt = requestRepository.findById(helpRequestId);
            if (hrOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Help request not found"));
            }
            HelpRequest hr = hrOpt.get();
            hr.setStatus("Completed");
            requestRepository.save(hr);

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndRequestId(user.getId(), hr.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(hr.getId())
                            .build());

            va.setStatus("Completed");
            va.setCompletedAt(LocalDateTime.now().toString());
            assignmentRepository.save(va);

            // Broadcast status change to citizen via socket
            socketIOService.sendToUser(hr.getCitizenId(), "request_updated", Map.of("request", hr));

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Help request marked as Completed"
            ));
        } else {
            Optional<EmergencyRequest> erOpt = emergencyRequestRepository.findById(id);
            if (erOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Emergency request not found"));
            }

            EmergencyRequest er = erOpt.get();
            er.setStatus("Completed");
            emergencyRequestRepository.save(er);

            VolunteerAssignment va = assignmentRepository
                    .findByVolunteerIdAndEmergencyRequestId(user.getId(), er.getId())
                    .orElse(VolunteerAssignment.builder()
                            .volunteerId(user.getId())
                            .requestId(-er.getId())
                            .emergencyRequestId(er.getId())
                            .build());

            va.setStatus("Completed");
            va.setCompletedAt(LocalDateTime.now().toString());
            assignmentRepository.save(va);

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Emergency request marked as Completed"
            ));
        }
    }

    @PostMapping("/emergency-requests/{id}/cancel")
    public ResponseEntity<?> cancelEmergencyRequest(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("volunteer")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Volunteer required."));
        }

        if (id < 0) {
            Long helpRequestId = -id;
            Optional<HelpRequest> hrOpt = requestRepository.findById(helpRequestId);
            if (hrOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Help request not found"));
            }
            HelpRequest hr = hrOpt.get();
            hr.setStatus("Pending"); // return back to pending pool
            requestRepository.save(hr);

            Optional<VolunteerAssignment> vaOpt = assignmentRepository
                    .findByVolunteerIdAndRequestId(user.getId(), hr.getId());
            vaOpt.ifPresent(assignmentRepository::delete);

            // Broadcast status change to citizen via socket
            socketIOService.sendToUser(hr.getCitizenId(), "request_updated", Map.of("request", hr));

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Help request cancelled and returned to pending pool"
            ));
        } else {
            Optional<EmergencyRequest> erOpt = emergencyRequestRepository.findById(id);
            if (erOpt.isEmpty()) {
                return ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("success", false, "message", "Emergency request not found"));
            }

            EmergencyRequest er = erOpt.get();
            er.setStatus("Pending");
            emergencyRequestRepository.save(er);

            Optional<VolunteerAssignment> vaOpt = assignmentRepository
                    .findByVolunteerIdAndEmergencyRequestId(user.getId(), er.getId());
            
            vaOpt.ifPresent(assignmentRepository::delete);

            return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Emergency request cancelled and returned to pending pool"
            ));
        }
    }

    private double haversine(double lat1, double lon1, double lat2, double lon2) {
        double R = 6371; // km
        double dLat = Math.toRadians(lat2 - lat1);
        double dLon = Math.toRadians(lon2 - lon1);
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                   Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) *
                   Math.sin(dLon / 2) * Math.sin(dLon / 2);
        double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return R * c;
    }
}
