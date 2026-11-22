package com.reliefsync.api.services;

import com.reliefsync.api.models.*;
import com.reliefsync.api.repositories.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.time.LocalDateTime;
import java.util.*;

@Service
public class AllocationService {

    private final HelpRequestRepository requestRepository;
    private final DisasterRepository disasterRepository;
    private final UserRepository userRepository;
    private final ResourceRepository resourceRepository;
    private final VolunteerAssignmentRepository assignmentRepository;
    private final SocketIOService socketIOService;

    public AllocationService(HelpRequestRepository requestRepository,
                             DisasterRepository disasterRepository,
                             UserRepository userRepository,
                             ResourceRepository resourceRepository,
                             VolunteerAssignmentRepository assignmentRepository,
                             SocketIOService socketIOService) {
        this.requestRepository = requestRepository;
        this.disasterRepository = disasterRepository;
        this.userRepository = userRepository;
        this.resourceRepository = resourceRepository;
        this.assignmentRepository = assignmentRepository;
        this.socketIOService = socketIOService;
    }

    @Transactional
    public List<Map<String, Object>> performAllocation() {
        // 1. Get all active disaster IDs
        List<Long> activeDisasterIds = disasterRepository.findAll().stream()
                .filter(d -> "Active".equalsIgnoreCase(d.getStatus()))
                .map(Disaster::getId)
                .toList();

        if (activeDisasterIds.isEmpty()) {
            return Collections.emptyList();
        }

        // 2. Get pending requests for active disasters (or general emergency requests when a disaster is active)
        Long primaryDisasterId = activeDisasterIds.get(0);
        List<HelpRequest> requests = requestRepository.findAll().stream()
                .filter(r -> "Pending".equalsIgnoreCase(r.getStatus()))
                .filter(r -> r.getDisasterId() == null || activeDisasterIds.contains(r.getDisasterId()))
                .sorted((r1, r2) -> {
                    // Sort by urgency: Critical=1, High=2, Medium=3, Low=4
                    int val1 = getUrgencyValue(r1.getUrgency());
                    int val2 = getUrgencyValue(r2.getUrgency());
                    if (val1 != val2) {
                        return Integer.compare(val1, val2);
                    }
                    // Secondary sort: created_at ASC
                    return r1.getCreatedAt().compareTo(r2.getCreatedAt());
                })
                .limit(20)
                .toList();

        List<Map<String, Object>> allocated = new ArrayList<>();
        Set<Long> usedVolunteers = new HashSet<>();

        for (HelpRequest request : requests) {
            // Find active volunteer assignments to filter available volunteers
            List<Long> busyVolunteerIds = assignmentRepository.findAll().stream()
                    .filter(va -> "Assigned".equalsIgnoreCase(va.getStatus()) || "In Progress".equalsIgnoreCase(va.getStatus()))
                    .map(VolunteerAssignment::getVolunteerId)
                    .toList();

            // Find an eligible volunteer who is available and not busy
            Optional<User> volunteerOpt = userRepository.findByRole("volunteer").stream()
                    .filter(u -> u.getIsAvailable() != null && u.getIsAvailable() == 1)
                    .filter(u -> "Eligible".equalsIgnoreCase(u.getEligibilityStatus()))
                    .filter(u -> !busyVolunteerIds.contains(u.getId()))
                    .filter(u -> !usedVolunteers.contains(u.getId()))
                    .findFirst();

            if (volunteerOpt.isEmpty()) {
                continue; // No volunteer available
            }

            User volunteer = volunteerOpt.get();
            usedVolunteers.add(volunteer.getId());

            // Find matching resource (status = 'Available' and quantity > 0)
            Optional<Resource> resourceOpt = resourceRepository.findByStatus("Available").stream()
                    .filter(r -> r.getQuantity() != null && r.getQuantity() > 0)
                    .max(Comparator.comparingInt(Resource::getQuantity)); // Select resource with maximum quantity

            Long resourceId = resourceOpt.map(Resource::getId).orElse(null);

            // Create assignment
            VolunteerAssignment assignment = assignmentRepository.save(VolunteerAssignment.builder()
                    .volunteerId(volunteer.getId())
                    .requestId(request.getId())
                    .resourceId(resourceId)
                    .disasterId(request.getDisasterId() != null ? request.getDisasterId() : primaryDisasterId)
                    .status("Assigned")
                    .build());

            // Update request status
            request.setStatus("Assigned");
            requestRepository.save(request);

            // Mark volunteer as unavailable
            volunteer.setIsAvailable(0);
            userRepository.save(volunteer);

            // Mark resource as Reserved
            if (resourceId != null) {
                Resource resource = resourceOpt.get();
                resource.setStatus("Reserved");
                resourceRepository.save(resource);
            }

            // Save record to list
            Map<String, Object> allocationItem = new HashMap<>();
            allocationItem.put("assignment", assignment);
            allocationItem.put("request", request);
            allocationItem.put("volunteer_id", volunteer.getId());
            allocated.add(allocationItem);
        }

        // Trigger Socket.io notifies outside of loop or asynchronously
        for (Map<String, Object> item : allocated) {
            VolunteerAssignment assignment = (VolunteerAssignment) item.get("assignment");
            HelpRequest req = (HelpRequest) item.get("request");
            Long volunteerId = (Long) item.get("volunteer_id");

            socketIOService.sendToUser(volunteerId, "assignment_created", Map.of(
                    "assignment", assignment,
                    "request", req
            ));

            socketIOService.sendToUser(req.getCitizenId(), "request_updated", Map.of(
                    "request_id", req.getId(),
                    "status", "Assigned",
                    "message", "A volunteer has been assigned to your request!"
            ));
        }

        return allocated;
    }

    private int getUrgencyValue(String urgency) {
        if (urgency == null) return 4;
        switch (urgency) {
            case "Critical": return 1;
            case "High": return 2;
            case "Medium": return 3;
            default: return 4;
        }
    }
}
