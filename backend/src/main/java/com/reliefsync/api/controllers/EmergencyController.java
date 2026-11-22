package com.reliefsync.api.controllers;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.reliefsync.api.models.EmergencyRequest;
import com.reliefsync.api.models.Notification;
import com.reliefsync.api.models.SafeZone;
import com.reliefsync.api.models.User;
import com.reliefsync.api.models.UserLocation;
import com.reliefsync.api.repositories.*;
import com.reliefsync.api.services.SocketIOService;
import jakarta.servlet.http.HttpServletRequest;
import lombok.Data;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.*;

@RestController
@RequestMapping("/api")
public class EmergencyController {

    private final EmergencyRequestRepository emergencyRequestRepository;
    private final UserLocationRepository userLocationRepository;
    private final UserRepository userRepository;
    private final SafeZoneRepository safeZoneRepository;
    private final NotificationRepository notificationRepository;
    private final SocketIOService socketIOService;
    private final ObjectMapper objectMapper = new ObjectMapper();
    private final Map<String, List<Map<String, Object>>> hospitalCache = new java.util.concurrent.ConcurrentHashMap<>();

    public EmergencyController(EmergencyRequestRepository emergencyRequestRepository,
                               UserLocationRepository userLocationRepository,
                               UserRepository userRepository,
                               SafeZoneRepository safeZoneRepository,
                               NotificationRepository notificationRepository,
                               SocketIOService socketIOService) {
        this.emergencyRequestRepository = emergencyRequestRepository;
        this.userLocationRepository = userLocationRepository;
        this.userRepository = userRepository;
        this.safeZoneRepository = safeZoneRepository;
        this.notificationRepository = notificationRepository;
        this.socketIOService = socketIOService;
    }

    public static double haversine(double lat1, double lon1, double lat2, double lon2) {
        double R = 6371; // km
        double dLat = Math.toRadians(lat2 - lat1);
        double dLon = Math.toRadians(lon2 - lon1);
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                   Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) *
                   Math.sin(dLon / 2) * Math.sin(dLon / 2);
        double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return R * c;
    }

    @PostMapping("/emergency/sos")
    public ResponseEntity<?> triggerSOS(HttpServletRequest request, @RequestBody SOSRequest req) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        if (req.getLatitude() == null || req.getLongitude() == null) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "Location coordinates required."));
        }

        String alertType = req.getAlertType() != null ? req.getAlertType() : "General";
        String message = req.getMessage() != null ? req.getMessage() : "";

        // 1. Save emergency request in DB
        EmergencyRequest er = emergencyRequestRepository.save(EmergencyRequest.builder()
                .citizenId(user.getId())
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .alertType(alertType)
                .message(message)
                .status("Active")
                .build());

        // 2. Find nearby responders (NGOs and Volunteers) within 50km
        List<User> allUsers = userRepository.findAll();
        List<User> nearbyResponders = allUsers.stream()
                .filter(u -> !u.getId().equals(user.getId()))
                .filter(u -> "ngo".equalsIgnoreCase(u.getRole()) || "volunteer".equalsIgnoreCase(u.getRole()))
                .filter(u -> u.getLatitude() != null && u.getLongitude() != null)
                .filter(u -> haversine(req.getLatitude(), req.getLongitude(), u.getLatitude(), u.getLongitude()) <= 50)
                .toList();

        long ngosCount = nearbyResponders.stream().filter(r -> "ngo".equalsIgnoreCase(r.getRole())).count();
        long volunteersCount = nearbyResponders.stream().filter(r -> "volunteer".equalsIgnoreCase(r.getRole())).count();

        // 3. Broadcast SOS Alert via Socket.IO
        Map<String, Object> alertPayload = new HashMap<>();
        alertPayload.put("type", "SOS_ALERT");
        alertPayload.put("requestId", er.getId());
        alertPayload.put("citizenId", user.getId());
        alertPayload.put("citizenName", user.getName());
        alertPayload.put("citizenPhone", user.getPhone());
        alertPayload.put("latitude", req.getLatitude());
        alertPayload.put("longitude", req.getLongitude());
        alertPayload.put("alert_type", alertType);
        alertPayload.put("message", message.isEmpty() ? "Immediate emergency assistance requested" : message);
        alertPayload.put("timestamp", LocalDateTime.now().toString());

        // Notify ALL responders (NGOs, Volunteers, Admins)
        List<User> allResponders = allUsers.stream()
                .filter(u -> !u.getId().equals(user.getId()))
                .filter(u -> "ngo".equalsIgnoreCase(u.getRole()) || "volunteer".equalsIgnoreCase(u.getRole()) || "admin".equalsIgnoreCase(u.getRole()))
                .toList();

        for (User r : allResponders) {
            socketIOService.sendToUser(r.getId(), "sos_alert", alertPayload);
            try {
                notificationRepository.save(Notification.builder()
                        .userId(r.getId())
                        .type("SOS")
                        .message("🚨 SOS ALERT: " + user.getName() + " needs help! (" + alertType + ") - " +
                                (message.isEmpty() ? "Immediate help required" : message))
                        .readStatus(0)
                        .build());
            } catch (Exception ignored) {}
        }

        // Targeted dispatch strictly to NGO, Volunteer, and Admin role rooms (Never broadcast to citizens)
        socketIOService.sendToRole("ngo", "sos_alert", alertPayload);
        socketIOService.sendToRole("volunteer", "sos_alert", alertPayload);
        socketIOService.sendToRole("admin", "sos_alert", alertPayload);
        socketIOService.sendToRole("ngo", "new_sos_alert", alertPayload);
        socketIOService.sendToRole("volunteer", "new_sos_alert", alertPayload);
        socketIOService.sendToRole("admin", "new_sos_alert", alertPayload);

        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                "success", true,
                "message", String.format("SOS sent! Notified %d responders.", allResponders.size()),
                "requestId", er.getId(),
                "notified", Map.of("ngos", ngosCount, "volunteers", volunteersCount)
        ));
    }

    @PostMapping("/citizen/location")
    public ResponseEntity<?> updateLiveLocation(HttpServletRequest request, @RequestBody LocationUpdate req) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        if (req.getLatitude() == null || req.getLongitude() == null) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "Coordinates required."));
        }

        // Save into locations history
        userLocationRepository.save(UserLocation.builder()
                .citizenId(user.getId())
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .isSharing(1)
                .build());

        // Update user's current coordinates
        user.setLatitude(req.getLatitude());
        user.setLongitude(req.getLongitude());
        userRepository.save(user);

        // Broadcast to socket clients
        socketIOService.broadcast("citizen_location_update", Map.of(
                "userId", user.getId(),
                "name", user.getName(),
                "latitude", req.getLatitude(),
                "longitude", req.getLongitude(),
                "timestamp", LocalDateTime.now().toString()
        ));

        return ResponseEntity.ok(Map.of("success", true, "message", "Location updated and broadcast."));
    }

    @GetMapping("/weather")
    public ResponseEntity<?> getWeather(@RequestParam Double lat, @RequestParam Double lon) {
        String urlString = String.format("https://api.open-meteo.com/v1/forecast?latitude=%f&longitude=%f&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m,surface_pressure,visibility", lat, lon);

        try {
            HttpClient client = HttpClient.newHttpClient();
            HttpRequest httpRequest = HttpRequest.newBuilder()
                    .uri(URI.create(urlString))
                    .header("User-Agent", "ReliefSync/1.0")
                    .build();

            HttpResponse<String> response = client.send(httpRequest, HttpResponse.BodyHandlers.ofString());
            
            JsonNode rootNode = objectMapper.readTree(response.body());
            JsonNode current = rootNode.path("current");
            if (current.isMissingNode()) {
                throw new RuntimeException("Missing weather data");
            }

            int wmoCode = current.path("weather_code").asInt();
            String condition = "Clear";
            String icon = "01d";
            if (wmoCode >= 1 && wmoCode <= 3) { condition = "Cloudy"; icon = "03d"; }
            else if (wmoCode >= 45 && wmoCode <= 48) { condition = "Foggy"; icon = "50d"; }
            else if (wmoCode >= 51 && wmoCode <= 67) { condition = "Rain"; icon = "10d"; }
            else if (wmoCode >= 71 && wmoCode <= 82) { condition = "Snow"; icon = "13d"; }
            else if (wmoCode >= 95) { condition = "Thunderstorm"; icon = "11d"; }

            Map<String, Object> weather = new HashMap<>();
            weather.put("temp", Math.round(current.path("temperature_2m").asDouble()));
            weather.put("feels_like", Math.round(current.path("apparent_temperature").asDouble()));
            weather.put("condition", condition);
            weather.put("icon", icon);
            weather.put("humidity", current.path("relative_humidity_2m").asInt());
            weather.put("wind_speed", Math.round(current.path("wind_speed_10m").asDouble()));
            weather.put("visibility", Math.round(current.path("visibility").asDouble() / 1000));
            weather.put("city", "Current Location");
            weather.put("pressure", current.path("surface_pressure").asDouble());

            return ResponseEntity.ok(Map.of("success", true, "weather", weather));

        } catch (Exception e) {
            System.err.println("Weather API error, sending mock: " + e.getMessage());
            return ResponseEntity.ok(Map.of("success", true, "mock", true, "weather", getMockWeather()));
        }
    }

    @GetMapping("/hospitals")
    public ResponseEntity<?> getHospitals(HttpServletRequest request, @RequestParam Double lat, @RequestParam Double lon) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        // 1. Check in-memory cache first
        String cacheKey = String.format(Locale.US, "%.2f,%.2f", lat, lon);
        if (hospitalCache.containsKey(cacheKey)) {
            System.out.println("[Cache Hit] Returning hospitals for key " + cacheKey);
            return ResponseEntity.ok(Map.of("success", true, "hospitals", hospitalCache.get(cacheKey)));
        }

        List<Map<String, Object>> hospitals = new ArrayList<>();

        // 2. Query OpenStreetMap Nominatim for real hospitals around the exact GPS location
        try {
            double delta = 0.20; // ~22 km bounding box around user's GPS
            double minLon = lon - delta;
            double maxLon = lon + delta;
            double minLat = lat - delta;
            double maxLat = lat + delta;

            String nominatimUrl = String.format(Locale.US,
                "https://nominatim.openstreetmap.org/search?q=hospital&format=json&viewbox=%f,%f,%f,%f&bounded=1&limit=25",
                minLon, maxLat, maxLon, minLat
            );

            HttpClient client = HttpClient.newBuilder()
                    .connectTimeout(Duration.ofSeconds(6))
                    .build();

            HttpRequest req = HttpRequest.newBuilder()
                    .uri(URI.create(nominatimUrl))
                    .header("User-Agent", "ReliefSyncPro/1.0 (disaster-relief@reliefsync.org)")
                    .timeout(Duration.ofSeconds(6))
                    .GET()
                    .build();

            HttpResponse<String> resp = client.send(req, HttpResponse.BodyHandlers.ofString());
            if (resp.statusCode() == 200) {
                JsonNode items = objectMapper.readTree(resp.body());
                if (items.isArray() && items.size() > 0) {
                    for (JsonNode item : items) {
                        double hLat = Double.parseDouble(item.path("lat").asText());
                        double hLon = Double.parseDouble(item.path("lon").asText());
                        String displayName = item.path("display_name").asText();
                        String name = item.has("name") && !item.path("name").asText().isEmpty() 
                                ? item.path("name").asText() 
                                : displayName.split(",")[0].trim();
                        
                        String address = displayName.contains(",") 
                                ? displayName.substring(displayName.indexOf(",") + 1).trim()
                                : displayName;

                        double dist = haversine(lat, lon, hLat, hLon);

                        Map<String, Object> h = new HashMap<>();
                        h.put("name", name);
                        h.put("address", address);
                        h.put("lat", hLat);
                        h.put("lon", hLon);
                        h.put("distance", Math.round(dist * 10.0) / 10.0);
                        h.put("phone", "+91 108");
                        hospitals.add(h);
                    }
                }
            }
        } catch (Exception e) {
            System.err.println("Nominatim real hospital fetch error: " + e.getMessage());
        }

        // 3. Fallback: Query Overpass API with proper User-Agent
        if (hospitals.isEmpty()) {
            try {
                String query = String.format(Locale.US,
                    "[out:json][timeout:8];" +
                    "(node[\"amenity\"=\"hospital\"](around:25000,%f,%f);" +
                    "way[\"amenity\"=\"hospital\"](around:25000,%f,%f););" +
                    "out center 15;",
                    lat, lon, lat, lon
                );
                HttpClient client = HttpClient.newBuilder()
                        .connectTimeout(Duration.ofSeconds(8))
                        .build();
                HttpRequest httpRequest = HttpRequest.newBuilder()
                        .uri(URI.create("https://overpass-api.de/api/interpreter"))
                        .header("User-Agent", "ReliefSyncPro/1.0 (reliefsync@gmail.com)")
                        .header("Content-Type", "application/x-www-form-urlencoded")
                        .timeout(Duration.ofSeconds(8))
                        .POST(HttpRequest.BodyPublishers.ofString("data=" + URLEncoder.encode(query, "UTF-8")))
                        .build();

                HttpResponse<String> response = client.send(httpRequest, HttpResponse.BodyHandlers.ofString());
                if (response.statusCode() == 200) {
                    JsonNode rootNode = objectMapper.readTree(response.body());
                    JsonNode elements = rootNode.path("elements");
                    if (elements.isArray()) {
                        for (JsonNode element : elements) {
                            JsonNode tags = element.path("tags");
                            String name = tags.path("name").asText();
                            if (name.isEmpty() || name.equals("Hospital")) {
                                name = tags.path("operator").asText("Emergency Care Hospital");
                            }
                            double hospitalLat = element.has("lat") ? element.path("lat").asDouble() : element.path("center").path("lat").asDouble();
                            double hospitalLon = element.has("lon") ? element.path("lon").asDouble() : element.path("center").path("lon").asDouble();
                            double distance = haversine(lat, lon, hospitalLat, hospitalLon);

                            Map<String, Object> hMap = new HashMap<>();
                            hMap.put("name", name);
                            hMap.put("address", tags.path("addr:street").asText(String.format(Locale.US, "GPS: %.4f, %.4f", hospitalLat, hospitalLon)));
                            hMap.put("distance", Math.round(distance * 10.0) / 10.0);
                            hMap.put("phone", tags.path("phone").asText("+91 108"));
                            hMap.put("lat", hospitalLat);
                            hMap.put("lon", hospitalLon);
                            hospitals.add(hMap);
                        }
                    }
                }
            } catch (Exception e) {
                System.err.println("OSM Overpass API error: " + e.getMessage());
            }
        }

        // 4. Return sorted by distance ascending and cache
        if (!hospitals.isEmpty()) {
            hospitals.sort(Comparator.comparingDouble(m -> (Double) m.get("distance")));
            hospitalCache.put(cacheKey, hospitals);
            return ResponseEntity.ok(Map.of("success", true, "hospitals", hospitals));
        }

        // 5. Fallback: closest coordinate entry or localized hospitals
        if (!hospitalCache.isEmpty()) {
            String closestKey = null;
            double minDistance = Double.MAX_VALUE;
            for (String key : hospitalCache.keySet()) {
                String[] parts = key.split(",");
                double cachedLat = Double.parseDouble(parts[0]);
                double cachedLon = Double.parseDouble(parts[1]);
                double dist = haversine(lat, lon, cachedLat, cachedLon);
                if (dist < minDistance) {
                    minDistance = dist;
                    closestKey = key;
                }
            }
            if (closestKey != null && minDistance < 50.0) {
                return ResponseEntity.ok(Map.of("success", true, "hospitals", hospitalCache.get(closestKey)));
            }
        }
        return ResponseEntity.ok(Map.of("success", true, "hospitals", getSimulatedHospitals(lat, lon)));
    }

    private List<Map<String, Object>> getSimulatedHospitals(double lat, double lon) {
        return List.of(
                Map.of("name", "Simulated City General Hospital", "address", "Main Hospital St, Area", "distance", 1.8, "phone", "555-0199", "lat", lat + 0.01, "lon", lon + 0.01),
                Map.of("name", "Simulated Care Clinic", "address", "Emergency Rd, Area", "distance", 3.2, "phone", "555-0244", "lat", lat - 0.02, "lon", lon + 0.02),
                Map.of("name", "Simulated District Hospital", "address", "Highway Lane, District", "distance", 5.5, "phone", "555-0311", "lat", lat + 0.03, "lon", lon - 0.01),
                Map.of("name", "Simulated Community Health Center", "address", "Service St, Town", "distance", 7.1, "phone", "555-0455", "lat", lat - 0.04, "lon", lon - 0.02)
        );
    }

    @GetMapping("/safety/zones")
    public ResponseEntity<?> getSafeZones() {
        try {
            List<SafeZone> zones = safeZoneRepository.findByIsActive(1);
            return ResponseEntity.ok(Map.of("success", true, "zones", zones));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Could not load safe zones."));
        }
    }

    @GetMapping("/responders")
    public ResponseEntity<?> getResponders(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<User> allUsers = userRepository.findAll();
        List<Map<String, Object>> volunteers = new ArrayList<>();
        List<Map<String, Object>> ngos = new ArrayList<>();

        for (User u : allUsers) {
            if ("volunteer".equalsIgnoreCase(u.getRole())) {
                Map<String, Object> map = new HashMap<>();
                map.put("id", u.getId());
                map.put("name", u.getName());
                map.put("phone", (u.getPhone() != null && !u.getPhone().isBlank()) ? u.getPhone() : "+91 74067 38896");
                map.put("email", u.getEmail());
                map.put("city", u.getCity() != null ? u.getCity() : "Chennai");
                map.put("isAvailable", u.getIsAvailable() != null && u.getIsAvailable() == 1);
                map.put("fitnessLevel", u.getFitnessLevel() != null ? u.getFitnessLevel() : "Active");
                map.put("bloodGroup", u.getBloodGroup() != null ? u.getBloodGroup() : "O+");
                map.put("isFirstAidTrained", u.getIsFirstAidTrained() != null && u.getIsFirstAidTrained() == 1);
                map.put("canLiftHeavy", u.getCanLiftHeavy() != null && u.getCanLiftHeavy() == 1);
                map.put("latitude", u.getLatitude());
                map.put("longitude", u.getLongitude());
                volunteers.add(map);
            } else if ("ngo".equalsIgnoreCase(u.getRole())) {
                Map<String, Object> map = new HashMap<>();
                map.put("id", u.getId());
                map.put("name", u.getName());
                map.put("phone", (u.getPhone() != null && !u.getPhone().isBlank()) ? u.getPhone() : "+91 90000 00002");
                map.put("email", u.getEmail());
                map.put("organization", u.getOrganization() != null ? u.getOrganization() : u.getName());
                map.put("city", u.getCity() != null ? u.getCity() : "Chennai");
                map.put("isAvailable", u.getIsAvailable() != null && u.getIsAvailable() == 1);
                map.put("latitude", u.getLatitude());
                map.put("longitude", u.getLongitude());
                ngos.add(map);
            }
        }

        return ResponseEntity.ok(Map.of(
                "success", true,
                "volunteers", volunteers,
                "ngos", ngos
        ));
    }

    @GetMapping("/emergency/sos")
    public ResponseEntity<?> getMySOS(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        List<EmergencyRequest> requests = emergencyRequestRepository.findByCitizenIdOrderByCreatedAtDesc(user.getId());
        // Limit to 10
        if (requests.size() > 10) {
            requests = requests.subList(0, 10);
        }

        return ResponseEntity.ok(Map.of("success", true, "requests", requests));
    }

    private Map<String, Object> getMockWeather() {
        Map<String, Object> mock = new HashMap<>();
        mock.put("temp", 28);
        mock.put("feels_like", 32);
        mock.put("condition", "Mostly Sunny");
        mock.put("icon", "01d");
        mock.put("humidity", 65);
        mock.put("wind_speed", 12);
        mock.put("visibility", 10);
        mock.put("city", "Chennai (Simulated)");
        mock.put("pressure", 1012);
        return mock;
    }

    // DTOs
    @Data
    public static class SOSRequest {
        private Double latitude;
        private Double longitude;
        private String alertType;
        private String message;
    }

    @Data
    public static class LocationUpdate {
        private Double latitude;
        private Double longitude;
    }
}
