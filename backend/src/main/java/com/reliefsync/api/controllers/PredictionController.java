package com.reliefsync.api.controllers;

import com.reliefsync.api.models.User;
import com.reliefsync.api.models.PredictionHistory;
import com.reliefsync.api.services.PredictionService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.data.domain.Page;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/prediction")
public class PredictionController {

    private final PredictionService predictionService;

    public PredictionController(PredictionService predictionService) {
        this.predictionService = predictionService;
    }

    private ResponseEntity<?> checkAdmin(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null || !user.getRole().equalsIgnoreCase("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Forbidden - Admin access required"));
        }
        return null;
    }

    @GetMapping("/weather")
    public ResponseEntity<?> fetchLiveWeather(
            HttpServletRequest request,
            @RequestParam Double lat,
            @RequestParam Double lon) {
        
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            Map<String, Object> data = predictionService.fetchLiveWeatherAndAddress(lat, lon);
            return ResponseEntity.ok(Map.of("success", true, "data", data));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @GetMapping("/search-location")
    public ResponseEntity<?> searchLocations(
            HttpServletRequest request,
            @RequestParam String query) {
        
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            List<Map<String, Object>> results = predictionService.searchLocations(query);
            return ResponseEntity.ok(Map.of("success", true, "data", results));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @PostMapping("/predict")
    public ResponseEntity<?> predictRisk(
            HttpServletRequest request,
            @RequestBody Map<String, Object> inputs) {
        
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        User user = (User) request.getAttribute("user");
        try {
            Map<String, Object> result = predictionService.predictRisk(user.getId(), user.getName(), inputs);
            return ResponseEntity.ok(result);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @PostMapping("/train")
    public ResponseEntity<?> trainModel(HttpServletRequest request) {
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            Map<String, Object> status = predictionService.triggerTraining();
            return ResponseEntity.ok(status);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @PostMapping("/dataset")
    public ResponseEntity<?> uploadDataset(
            HttpServletRequest request,
            @RequestBody Map<String, String> body) {
        
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        String csvContent = body.get("csv");
        if (csvContent == null || csvContent.trim().isEmpty()) {
            return ResponseEntity.badRequest()
                    .body(Map.of("success", false, "message", "CSV content is required in key 'csv'"));
        }

        try {
            Map<String, Object> res = predictionService.forwardDataset(csvContent);
            return ResponseEntity.ok(res);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @GetMapping("/dataset/preview")
    public ResponseEntity<?> previewDataset(HttpServletRequest request) {
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            Map<String, Object> preview = predictionService.triggerDatasetPreview();
            return ResponseEntity.ok(preview);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @GetMapping("/history")
    public ResponseEntity<?> getHistory(
            HttpServletRequest request,
            @RequestParam(required = false) String location,
            @RequestParam(required = false) String startDate,
            @RequestParam(required = false) String endDate,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size) {
        
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            Page<PredictionHistory> historyPage = predictionService.getHistory(location, startDate, endDate, page, size);
            return ResponseEntity.ok(Map.of(
                    "success", true,
                    "history", historyPage.getContent(),
                    "total", historyPage.getTotalElements(),
                    "totalPages", historyPage.getTotalPages()
            ));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }

    @GetMapping("/analytics")
    public ResponseEntity<?> getAnalytics(HttpServletRequest request) {
        ResponseEntity<?> authCheck = checkAdmin(request);
        if (authCheck != null) return authCheck;

        try {
            Map<String, Object> analytics = predictionService.getAnalytics();
            return ResponseEntity.ok(Map.of("success", true, "analytics", analytics));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", e.getMessage()));
        }
    }
}
