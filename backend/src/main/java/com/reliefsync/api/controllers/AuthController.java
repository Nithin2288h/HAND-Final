package com.reliefsync.api.controllers;

import com.reliefsync.api.middleware.JwtTokenProvider;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.UserRepository;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.Data;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtTokenProvider tokenProvider;

    public AuthController(UserRepository userRepository, PasswordEncoder passwordEncoder, JwtTokenProvider tokenProvider) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.tokenProvider = tokenProvider;
    }

    @PostMapping("/register")
    public ResponseEntity<?> register(@Valid @RequestBody RegisterRequest req) {
        Optional<User> existing = userRepository.findByEmail(req.getEmail());
        if (existing.isPresent()) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(Map.of("success", false, "message", "Email already registered"));
        }

        User user = User.builder()
                .name(req.getName())
                .email(req.getEmail())
                .password(passwordEncoder.encode(req.getPassword()))
                .role(req.getRole() != null ? req.getRole() : "citizen")
                .latitude(req.getLatitude())
                .longitude(req.getLongitude())
                .phone(req.getPhone())
                .organization(req.getOrganization())
                .age(req.getAge())
                .eligibilityStatus(req.getRole() != null && req.getRole().equals("volunteer") ? 
                        (req.getAge() != null && req.getAge() >= 18 ? "Eligible" : "Ineligible") : "Eligible")
                .isAvailable(1)
                .build();

        User savedUser = userRepository.save(user);
        
        // Hide password in response
        User responseUser = User.builder()
                .id(savedUser.getId())
                .name(savedUser.getName())
                .email(savedUser.getEmail())
                .role(savedUser.getRole())
                .latitude(savedUser.getLatitude())
                .longitude(savedUser.getLongitude())
                .phone(savedUser.getPhone())
                .organization(savedUser.getOrganization())
                .age(savedUser.getAge())
                .isAvailable(savedUser.getIsAvailable())
                .eligibilityStatus(savedUser.getEligibilityStatus())
                .emergencyContact(savedUser.getEmergencyContact())
                .city(savedUser.getCity())
                .bloodGroup(savedUser.getBloodGroup())
                .fitnessLevel(savedUser.getFitnessLevel())
                .canLiftHeavy(savedUser.getCanLiftHeavy())
                .isFirstAidTrained(savedUser.getIsFirstAidTrained())
                .availableEmergency(savedUser.getAvailableEmergency())
                .medicalConditions(savedUser.getMedicalConditions())
                .medicalDescription(savedUser.getMedicalDescription())
                .hasCompletedTest(savedUser.getHasCompletedTest())
                .createdAt(savedUser.getCreatedAt())
                .build();

        String token = tokenProvider.generateToken(savedUser.getId(), savedUser.getEmail(), savedUser.getRole());

        Map<String, Object> body = new HashMap<>();
        body.put("success", true);
        body.put("message", "Registration successful");
        body.put("token", token);
        body.put("user", responseUser);

        return ResponseEntity.status(HttpStatus.CREATED).body(body);
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(@Valid @RequestBody LoginRequest req) {
        Optional<User> userOpt = userRepository.findByEmail(req.getEmail());
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Invalid email or password"));
        }

        User user = userOpt.get();
        if (!passwordEncoder.matches(req.getPassword(), user.getPassword())) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Invalid email or password"));
        }

        // Hide password in response
        User responseUser = User.builder()
                .id(user.getId())
                .name(user.getName())
                .email(user.getEmail())
                .role(user.getRole())
                .latitude(user.getLatitude())
                .longitude(user.getLongitude())
                .phone(user.getPhone())
                .organization(user.getOrganization())
                .age(user.getAge())
                .isAvailable(user.getIsAvailable())
                .eligibilityStatus(user.getEligibilityStatus())
                .emergencyContact(user.getEmergencyContact())
                .city(user.getCity())
                .bloodGroup(user.getBloodGroup())
                .fitnessLevel(user.getFitnessLevel())
                .canLiftHeavy(user.getCanLiftHeavy())
                .isFirstAidTrained(user.getIsFirstAidTrained())
                .availableEmergency(user.getAvailableEmergency())
                .medicalConditions(user.getMedicalConditions())
                .medicalDescription(user.getMedicalDescription())
                .hasCompletedTest(user.getHasCompletedTest())
                .createdAt(user.getCreatedAt())
                .build();

        String token = tokenProvider.generateToken(user.getId(), user.getEmail(), user.getRole());

        Map<String, Object> body = new HashMap<>();
        body.put("success", true);
        body.put("message", "Login successful");
        body.put("token", token);
        body.put("user", responseUser);

        return ResponseEntity.ok(body);
    }

    @GetMapping("/me")
    public ResponseEntity<?> getMe(HttpServletRequest request) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "User not found"));
        }
        return ResponseEntity.ok(Map.of("success", true, "user", user));
    }

    @GetMapping("/users")
    public ResponseEntity<?> getAllUsers(HttpServletRequest request) {
        User requester = (User) request.getAttribute("user");
        if (requester == null || !requester.getRole().equals("admin")) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "message", "Access denied. Required role: admin"));
        }

        List<User> users = userRepository.findAll();
        // Hide passwords
        users.forEach(u -> u.setPassword(null));
        return ResponseEntity.ok(Map.of("success", true, "users", users));
    }

    @PostMapping("/fcm-token")
    public ResponseEntity<?> saveFcmToken(HttpServletRequest request, @RequestBody Map<String, String> body) {
        User user = (User) request.getAttribute("user");
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        String fcmToken = body.get("fcm_token");
        if (fcmToken == null || fcmToken.isBlank()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Map.of("success", false, "message", "fcm_token is required"));
        }

        // Disassociate this token from any other user who previously logged in on this physical device
        List<User> existingWithToken = userRepository.findAll();
        for (User other : existingWithToken) {
            if (!other.getId().equals(user.getId()) && fcmToken.equals(other.getFcmToken())) {
                other.setFcmToken(null);
                userRepository.save(other);
                System.out.println("[FCM] 🔄 Cleared stale device token from previous user " + other.getId());
            }
        }

        user.setFcmToken(fcmToken);
        userRepository.save(user);
        System.out.println("[FCM] ✅ Token saved for user " + user.getId());

        return ResponseEntity.ok(Map.of("success", true, "message", "FCM token saved"));
    }

    // DTO Classes
    @Data
    public static class RegisterRequest {
        @NotBlank(message = "Name is required")
        private String name;

        @NotBlank(message = "Email is required")
        @Email(message = "Valid email required")
        private String email;

        @NotBlank(message = "Password is required")
        @Size(min = 6, message = "Password min 6 characters")
        private String password;

        private String role;
        private Double latitude;
        private Double longitude;
        private String phone;
        private String organization;
        private Integer age;
    }

    @Data
    public static class LoginRequest {
        @NotBlank(message = "Email is required")
        @Email(message = "Valid email required")
        private String email;

        @NotBlank(message = "Password is required")
        private String password;
    }
}
