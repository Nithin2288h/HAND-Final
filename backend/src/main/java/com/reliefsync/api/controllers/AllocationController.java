package com.reliefsync.api.controllers;

import com.reliefsync.api.models.User;
import com.reliefsync.api.services.AllocationService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping({"/api/allocation", "/api/allocate"})
public class AllocationController {

    private final AllocationService allocationService;

    public AllocationController(AllocationService allocationService) {
        this.allocationService = allocationService;
    }

    @PostMapping
    public ResponseEntity<?> allocate(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Admin required."));
        }

        try {
            List<Map<String, Object>> assignments = allocationService.performAllocation();
            return ResponseEntity.ok(Map.of(
                    "success", true,
                    "message", String.format("Allocation complete. %d request(s) assigned.", assignments.size()),
                    "allocated", assignments.size(),
                    "assignments", assignments
            ));
        } catch (Exception e) {
            System.err.println("Allocation error: " + e.getMessage());
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Server error during allocation"));
        }
    }
}
