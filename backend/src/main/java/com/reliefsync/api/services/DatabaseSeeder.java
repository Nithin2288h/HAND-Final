package com.reliefsync.api.services;

import com.reliefsync.api.models.SafeZone;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.SafeZoneRepository;
import com.reliefsync.api.repositories.UserRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import java.time.LocalDateTime;

@Component
public class DatabaseSeeder implements CommandLineRunner {

    private final UserRepository userRepository;
    private final SafeZoneRepository safeZoneRepository;
    private final PasswordEncoder passwordEncoder;

    public DatabaseSeeder(UserRepository userRepository, SafeZoneRepository safeZoneRepository, PasswordEncoder passwordEncoder) {
        this.userRepository = userRepository;
        this.safeZoneRepository = safeZoneRepository;
        this.passwordEncoder = passwordEncoder;
    }

    @Override
    public void run(String... args) {
        seedUsers();
        seedSafeZones();
    }

    private void seedUsers() {
        System.out.println("🌱 Seeding default users (checking existences)...");

        if (userRepository.findByEmail("admin@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Admin Authority")
                    .email("admin@reliefsync.com")
                    .password(passwordEncoder.encode("admin123"))
                    .role("admin")
                    .latitude(13.0827)
                    .longitude(80.2707)
                    .phone("+91-9000000001")
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .build());
        }

        if (userRepository.findByEmail("ngo@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Chennai Relief NGO")
                    .email("ngo@reliefsync.com")
                    .password(passwordEncoder.encode("ngo123"))
                    .role("ngo")
                    .latitude(13.0500)
                    .longitude(80.2100)
                    .phone("+91-9000000002")
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .build());
        }

        if (userRepository.findByEmail("bunnynithin2288h@gmail.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Volunteer Ravi")
                    .email("bunnynithin2288h@gmail.com")
                    .password(passwordEncoder.encode("vol123"))
                    .role("volunteer")
                    .latitude(13.1000)
                    .longitude(80.3000)
                    .phone("7406738896")
                    .age(25)
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .eligibilityStatus("Eligible")
                    .hasCompletedTest(1)
                    .build());
        }

        if (userRepository.findByEmail("ravi@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Volunteer Ravi")
                    .email("ravi@reliefsync.com")
                    .password(passwordEncoder.encode("vol123"))
                    .role("volunteer")
                    .latitude(13.1000)
                    .longitude(80.3000)
                    .phone("7406738896")
                    .age(25)
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .eligibilityStatus("Eligible")
                    .hasCompletedTest(1)
                    .build());
        }

        if (userRepository.findByEmail("priya@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Volunteer Priya")
                    .email("priya@reliefsync.com")
                    .password(passwordEncoder.encode("vol123"))
                    .role("volunteer")
                    .latitude(13.0600)
                    .longitude(80.2500)
                    .phone("+91-9000000004")
                    .age(24)
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .eligibilityStatus("Eligible")
                    .build());
        }

        if (userRepository.findByEmail("arjun@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Citizen Arjun")
                    .email("arjun@reliefsync.com")
                    .password(passwordEncoder.encode("citizen123"))
                    .role("citizen")
                    .latitude(13.0900)
                    .longitude(80.2800)
                    .phone("+91-9000000005")
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .build());
        }

        if (userRepository.findByEmail("meena@reliefsync.com").isEmpty()) {
            userRepository.save(User.builder()
                    .name("Citizen Meena")
                    .email("meena@reliefsync.com")
                    .password(passwordEncoder.encode("citizen123"))
                    .role("citizen")
                    .latitude(13.0700)
                    .longitude(80.2600)
                    .phone("+91-9000000006")
                    .isAvailable(1)
                    .createdAt(LocalDateTime.now().toString())
                    .build());
        }

        System.out.println("✅ Default users seeding check completed!");
    }

    private void seedSafeZones() {
        if (safeZoneRepository.count() > 0) {
            System.out.println("✅ DB already has safe zones, skipping seed");
            return;
        }

        System.out.println("🌱 Seeding default safe zones...");

        safeZoneRepository.save(SafeZone.builder()
                .name("Government Relief Camp - East")
                .latitude(13.0950)
                .longitude(80.2707)
                .type("Relief Camp")
                .capacity(500)
                .contact("1800-123-456")
                .isActive(1)
                .createdAt(LocalDateTime.now().toString())
                .build());

        safeZoneRepository.save(SafeZone.builder()
                .name("St. Thomas Hospital")
                .latitude(13.0827)
                .longitude(80.2707)
                .type("Hospital")
                .capacity(300)
                .contact("044-28512121")
                .isActive(1)
                .createdAt(LocalDateTime.now().toString())
                .build());

        safeZoneRepository.save(SafeZone.builder()
                .name("Central Food Distribution Center")
                .latitude(13.0780)
                .longitude(80.2521)
                .type("Food Center")
                .capacity(200)
                .contact("044-25220000")
                .isActive(1)
                .createdAt(LocalDateTime.now().toString())
                .build());

        safeZoneRepository.save(SafeZone.builder()
                .name("NGO Shelter - Helping Hands")
                .latitude(13.0604)
                .longitude(80.2496)
                .type("NGO Shelter")
                .capacity(150)
                .contact("9876543210")
                .isActive(1)
                .createdAt(LocalDateTime.now().toString())
                .build());

        System.out.println("✅ Default safe zones seeded successfully!");
    }
}
