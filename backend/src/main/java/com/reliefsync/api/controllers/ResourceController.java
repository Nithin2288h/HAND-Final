package com.reliefsync.api.controllers;

import com.reliefsync.api.models.Resource;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.ResourceRepository;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/resources")
public class ResourceController {

    private final ResourceRepository resourceRepository;

    public ResourceController(ResourceRepository resourceRepository) {
        this.resourceRepository = resourceRepository;
    }

    @GetMapping
    public ResponseEntity<?> getResources(
            HttpServletRequest request,
            @RequestParam(name = "disaster_id", required = false) Long disasterId) {
        
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<Resource> resources = resourceRepository.findAll();
        
        if (disasterId != null) {
            resources = resources.stream()
                    .filter(r -> disasterId.equals(r.getDisasterId()))
                    .collect(Collectors.toList());
        }

        return ResponseEntity.ok(Map.of("success", true, "resources", resources));
    }

    @PostMapping
    public ResponseEntity<?> createResource(HttpServletRequest request, @Valid @RequestBody ResourceRequest req) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("ngo") && !user.getRole().equals("admin"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Required role: ngo or admin"));
        }

        Resource resource = Resource.builder()
                .ngoId(user.getId())
                .type(req.getType())
                .name(req.getName())
                .quantity(req.getQuantity())
                .unit(req.getUnit() != null ? req.getUnit() : "units")
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .status("Available")
                .disasterId(req.getDisasterId())
                .build();

        Resource savedResource = resourceRepository.save(resource);
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("success", true, "resource", savedResource));
    }

    @PutMapping("/{id}")
    public ResponseEntity<?> updateResource(HttpServletRequest request, @PathVariable Long id, @RequestBody ResourceRequest req) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("ngo") && !user.getRole().equals("admin"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied."));
        }

        Optional<Resource> resourceOpt = resourceRepository.findById(id);
        if (resourceOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Resource not found"));
        }

        Resource resource = resourceOpt.get();

        // Admin can edit anything, NGO can only edit their own resource
        if (!user.getRole().equals("admin") && !resource.getNgoId().equals(user.getId())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Cannot modify another NGO's resource"));
        }

        if (req.getType() != null) resource.setType(req.getType());
        if (req.getName() != null) resource.setName(req.getName());
        if (req.getQuantity() != null) resource.setQuantity(req.getQuantity());
        if (req.getUnit() != null) resource.setUnit(req.getUnit());
        if (req.getLatitude() != null) resource.setLatitude(req.getLatitude());
        if (req.getLongitude() != null) resource.setLongitude(req.getLongitude());
        if (req.getStatus() != null) resource.setStatus(req.getStatus());
        if (req.getDisasterId() != null) resource.setDisasterId(req.getDisasterId());

        Resource updatedResource = resourceRepository.save(resource);
        return ResponseEntity.ok(Map.of("success", true, "resource", updatedResource));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<?> deleteResource(HttpServletRequest request, @PathVariable Long id) {
        User user = (User) request.getAttribute("user");
        if (user == null || (!user.getRole().equals("ngo") && !user.getRole().equals("admin"))) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied."));
        }

        Optional<Resource> resourceOpt = resourceRepository.findById(id);
        if (resourceOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(Map.of("success", false, "message", "Resource not found"));
        }

        Resource resource = resourceOpt.get();

        if (!user.getRole().equals("admin") && !resource.getNgoId().equals(user.getId())) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Cannot delete another NGO's resource"));
        }

        resourceRepository.delete(resource);
        return ResponseEntity.ok(Map.of("success", true, "message", "Resource deleted"));
    }

    // DTO
    @Data
    public static class ResourceRequest {
        @NotBlank(message = "Type required")
        private String type;

        @NotBlank(message = "Name required")
        private String name;

        @NotNull(message = "Quantity required")
        private Integer quantity;

        private String unit;
        private Double latitude;
        private Double longitude;
        private String status;
        private Long disasterId;
    }
}
