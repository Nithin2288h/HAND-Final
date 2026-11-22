package com.reliefsync.api.services;

import com.reliefsync.api.models.Disaster;
import com.reliefsync.api.models.Notification;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.NotificationRepository;
import com.reliefsync.api.repositories.UserRepository;
import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.AndroidConfig;
import com.google.firebase.messaging.AndroidNotification;
import com.google.firebase.messaging.BatchResponse;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingException;
import com.google.firebase.messaging.MessagingErrorCode;
import com.google.firebase.messaging.MulticastMessage;
import com.google.firebase.messaging.SendResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

@Service
public class AlertNotificationService {

    private final UserRepository userRepository;
    private final NotificationRepository notificationRepository;
    private final SocketIOService socketIOService;
    private final ScheduledExecutorService scheduler = Executors.newScheduledThreadPool(2);

    @Value("${twilio.account.sid:}")
    private String twilioSid;

    @Value("${twilio.auth.token:}")
    private String twilioToken;

    @Value("${email.user:}")
    private String emailUser;

    public AlertNotificationService(UserRepository userRepository,
            NotificationRepository notificationRepository,
            SocketIOService socketIOService) {
        this.userRepository = userRepository;
        this.notificationRepository = notificationRepository;
        this.socketIOService = socketIOService;
    }

    public static double haversineDistance(double lat1, double lon1, double lat2, double lon2) {
        double R = 6371; // km
        double dLat = Math.toRadians(lat2 - lat1);
        double dLon = Math.toRadians(lon2 - lon1);
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) *
                        Math.sin(dLon / 2) * Math.sin(dLon / 2);
        double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return R * c;
    }

    public int sendDisasterAlerts(Disaster disaster) {
        System.out.println("[AlertService] Starting alerts for disaster: " + disaster.getName());

        List<User> users = userRepository.findAll();
        int notifiedCount = 0;
        List<User> fcmEligibleUsers = new ArrayList<>();

        for (User user : users) {
            String role = user.getRole() != null ? user.getRole().toLowerCase() : "";
            boolean isStaffOrResponder = role.equals("admin") || role.equals("ngo") || role.equals("volunteer");

            double dist = -1.0;
            if (user.getLatitude() != null && user.getLongitude() != null &&
                disaster.getLatitude() != null && disaster.getLongitude() != null) {
                dist = haversineDistance(
                        disaster.getLatitude(), disaster.getLongitude(),
                        user.getLatitude(), user.getLongitude());
            }

            int radius = disaster.getRadiusKm() != null ? disaster.getRadiusKm() : 100;
            boolean inRadius = (dist >= 0 && dist <= radius);
            boolean hasFcm = user.getFcmToken() != null && !user.getFcmToken().trim().isEmpty();
            boolean shouldNotify = isStaffOrResponder || inRadius;

            System.out.printf("[GeoCheck] User: %s, Role: %s, Distance: %.2fkm, Radius: %dkm, ShouldNotify: %b\n",
                    user.getName(), user.getRole(), dist, radius, shouldNotify);

            if (shouldNotify) {
                String distStr = dist >= 0
                        ? String.format("You are within %d km of the affected area.", (int) Math.round(dist))
                        : "Operational emergency alert dispatched to your response dashboard.";
                String message = String.format(
                        "⚠️ DISASTER ALERT: %s (%s) - Severity: %s. %s",
                        disaster.getName(), disaster.getType(), disaster.getSeverity(), distStr);

                Notification notification = notificationRepository.save(Notification.builder()
                        .userId(user.getId())
                        .disasterId(disaster.getId())
                        .type("disaster_alert")
                        .message(message)
                        .readStatus(0)
                        .build());

                // Real-time socket send to user's dashboard
                socketIOService.sendToUser(user.getId(), "notification", Map.of(
                        "notification", notification,
                        "disaster", disaster));
                notifiedCount++;

                // Collect users who have registered an FCM token for push notification
                if (user.getFcmToken() != null && !user.getFcmToken().trim().isEmpty()) {
                    fcmEligibleUsers.add(user);
                }

                // Process WhatsApp/Email and potential repeat alert
                processExternalNotifications(user, disaster, dist >= 0 ? dist : 0, message);
            }
        }

        // Global alert broadcast via Socket.IO to instantly notify all active dashboards
        socketIOService.broadcast("disaster_alert_broadcast", Map.of(
                "disaster", disaster,
                "notifiedCount", notifiedCount
        ));

        // Send FCM push notifications to all eligible recipients
        sendFcmDisasterAlerts(disaster, fcmEligibleUsers);

        return notifiedCount;
    }

    private void sendFcmDisasterAlerts(Disaster disaster, List<User> recipients) {
        if (recipients == null || recipients.isEmpty()) {
            System.out.println("[FCM Alert] No radius-matched users with registered FCM tokens found.");
            return;
        }

        if (FirebaseApp.getApps().isEmpty()) {
            System.out.println("[FCM Alert] FirebaseApp is not initialized. Skipping FCM push notification dispatch.");
            return;
        }

        try {
            // Deduplicate recipients by FCM token so each unique device receives at most 1
            // notification
            Map<String, User> uniqueRecipients = new LinkedHashMap<>();
            for (User u : recipients) {
                if (u.getFcmToken() != null && !u.getFcmToken().trim().isEmpty()) {
                    String token = u.getFcmToken().trim();
                    if (!uniqueRecipients.containsKey(token)
                            || "admin".equalsIgnoreCase(uniqueRecipients.get(token).getRole())) {
                        uniqueRecipients.put(token, u);
                    }
                }
            }
            List<User> distinctRecipients = new ArrayList<>(uniqueRecipients.values());

            String title = "HAND Disaster Alert: "
                    + (disaster.getName() != null ? disaster.getName() : "Emergency Alert");

            String locationInfo = (disaster.getLatitude() != null && disaster.getLongitude() != null)
                    ? String.format("Location: %.4f, %.4f", disaster.getLatitude(), disaster.getLongitude())
                    : "Location: Disaster Area";

            String descriptionText = (disaster.getDescription() != null && !disaster.getDescription().isBlank())
                    ? disaster.getDescription()
                    : "Immediate precautions advised.";

            String body = String.format("Type: %s | Severity: %s\n%s\n%s",
                    disaster.getType() != null ? disaster.getType() : "Unknown",
                    disaster.getSeverity() != null ? disaster.getSeverity() : "Medium",
                    descriptionText,
                    locationInfo);

            com.google.firebase.messaging.Notification fcmNotification = com.google.firebase.messaging.Notification
                    .builder()
                    .setTitle(title)
                    .setBody(body)
                    .build();

            AndroidConfig androidConfig = AndroidConfig.builder()
                    .setPriority(AndroidConfig.Priority.HIGH)
                    .setNotification(AndroidNotification.builder()
                            .setIcon("ic_stat_alert")
                            .setColor("#D32F2F")
                            .setChannelId("hand_disaster_channel")
                            .setSound("default")
                            .build())
                    .build();

            Map<String, String> dataPayload = new HashMap<>();
            dataPayload.put("type", "disaster_alert");
            dataPayload.put("disasterId", disaster.getId() != null ? String.valueOf(disaster.getId()) : "");
            dataPayload.put("disasterName", disaster.getName() != null ? disaster.getName() : "");
            dataPayload.put("disasterType", disaster.getType() != null ? disaster.getType() : "");
            dataPayload.put("severity", disaster.getSeverity() != null ? disaster.getSeverity() : "");
            dataPayload.put("description", disaster.getDescription() != null ? disaster.getDescription() : "");
            dataPayload.put("latitude", disaster.getLatitude() != null ? String.valueOf(disaster.getLatitude()) : "");
            dataPayload.put("longitude",
                    disaster.getLongitude() != null ? String.valueOf(disaster.getLongitude()) : "");

            // Process recipients in batches of up to 500 (Firebase Admin SDK Multicast
            // limit)
            int batchSize = 500;
            for (int i = 0; i < distinctRecipients.size(); i += batchSize) {
                int end = Math.min(i + batchSize, distinctRecipients.size());
                List<User> batchUsers = distinctRecipients.subList(i, end);

                List<String> tokens = new ArrayList<>();
                for (User u : batchUsers) {
                    tokens.add(u.getFcmToken().trim());
                }

                MulticastMessage multicastMessage = MulticastMessage.builder()
                        .setNotification(fcmNotification)
                        .setAndroidConfig(androidConfig)
                        .putAllData(dataPayload)
                        .addAllTokens(tokens)
                        .build();

                System.out.printf("[FCM Alert] Dispatching multicast notification to %d recipient(s)...\n",
                        tokens.size());
                BatchResponse batchResponse = FirebaseMessaging.getInstance().sendEachForMulticast(multicastMessage);

                int successCount = batchResponse.getSuccessCount();
                int failureCount = batchResponse.getFailureCount();
                System.out.printf("[FCM Alert] Batch delivery completed: %d succeeded, %d failed out of %d\n",
                        successCount, failureCount, tokens.size());

                List<SendResponse> responses = batchResponse.getResponses();
                for (int j = 0; j < responses.size(); j++) {
                    SendResponse sendResponse = responses.get(j);
                    User targetUser = batchUsers.get(j);
                    String masked = maskToken(tokens.get(j));

                    if (sendResponse.isSuccessful()) {
                        System.out.printf("[FCM Alert] ✅ Delivered to user: %s (ID: %d, Role: %s, Token: %s)\n",
                                targetUser.getName(), targetUser.getId(), targetUser.getRole(), masked);
                    } else {
                        FirebaseMessagingException exception = sendResponse.getException();
                        String errorMsg = exception != null ? exception.getMessage() : "Unknown error";
                        MessagingErrorCode errorCode = exception != null ? exception.getMessagingErrorCode() : null;

                        System.out.printf(
                                "[FCM Alert] ❌ Delivery failed for user: %s (ID: %d, Token: %s) - Error: %s\n",
                                targetUser.getName(), targetUser.getId(), masked, errorMsg);

                        // Only remove the token if Firebase explicitly confirms it is UNREGISTERED
                        if (errorCode == MessagingErrorCode.UNREGISTERED) {
                            System.out.printf(
                                    "[FCM Alert] Removing unregistered token from database for user: %s (ID: %d)\n",
                                    targetUser.getName(), targetUser.getId());
                            targetUser.setFcmToken(null);
                            userRepository.save(targetUser);
                        } else if (errorCode == MessagingErrorCode.INVALID_ARGUMENT) {
                            System.out.printf(
                                    "[FCM Alert] ⚠️ Invalid argument error for user: %s (ID: %d, Token: %s). Preserving token for diagnosis.\n",
                                    targetUser.getName(), targetUser.getId(), masked);
                        }
                    }
                }
            }
        } catch (Exception e) {
            System.err.println("[FCM Alert] ❌ Unexpected error during FCM dispatch: " + e.getMessage());
            e.printStackTrace();
        }
    }

    private String maskToken(String token) {
        if (token == null || token.length() <= 12) {
            return "***";
        }
        return token.substring(0, 6) + "..." + token.substring(token.length() - 4);
    }

    private void processExternalNotifications(User user, Disaster disaster, double dist, String originalMessage) {
        String alertMessage = getRoleBasedTemplate(user, disaster, dist);

        // Send Initial External Notifications
        sendMockWhatsApp(user.getPhone(), alertMessage);
        sendMockEmail(user.getEmail(), "DISASTER ALERT: " + disaster.getName(), alertMessage);

        logExternalAlertToDB(user.getId(), disaster.getId(), "WhatsApp", alertMessage);
        logExternalAlertToDB(user.getId(), disaster.getId(), "Email", "DISASTER ALERT: " + disaster.getName());

        // Schedule repeat after 2 minutes if within 50km
        if (dist <= 50) {
            System.out.println("[AlertService] Scheduling 2-minute repeat alert for " + user.getName());
            scheduler.schedule(() -> {
                System.out.println("[AlertService] Repeating alert for " + user.getName());
                sendMockWhatsApp(user.getPhone(), "REPEAT: " + alertMessage);
                sendMockEmail(user.getEmail(), "REPEAT DISASTER ALERT: " + disaster.getName(), alertMessage);
                logExternalAlertToDB(user.getId(), disaster.getId(), "WhatsApp (Repeat)", alertMessage);
            }, 2, TimeUnit.MINUTES);
        }
    }

    private String getRoleBasedTemplate(User user, Disaster disaster, double dist) {
        String base = String.format(
                "🚨 ALERT: %s (%s) detected near your area. Severity: %s. You are approximately %dkm away.",
                disaster.getName(), disaster.getType(), disaster.getSeverity(), (int) Math.round(dist));

        switch (user.getRole()) {
            case "ngo":
                return base
                        + "\n\nATTENTION NGO: Please mobilize resources and emergency supplies immediately to assist in the affected area.";
            case "volunteer":
                return base
                        + "\n\nVOLUNTEER REQUEST: We need your assistance on the ground. Please report your availability in the app or head to the nearest relief center.";
            case "citizen":
                return base
                        + "\n\nSAFETY ALERT: Please stay indoors, secure your property, and follow all official safety protocols. Emergency services are being deployed.";
            default:
                return base;
        }
    }

    private void sendMockWhatsApp(String phone, String message) {
        System.out.println("[MOCK WHATSAPP] To: " + phone + " | Message: " + message);
    }

    private void sendMockEmail(String email, String subject, String message) {
        System.out.println("[MOCK EMAIL] To: " + email + " | Subject: " + subject + " | Msg: " + message);
    }

    private void logExternalAlertToDB(Long userId, Long disasterId, String channel, String message) {
        try {
            String fullMsg = "[" + channel + "] " + message;
            if (fullMsg.length() > 255) {
                fullMsg = fullMsg.substring(0, 252) + "...";
            }
            notificationRepository.save(Notification.builder()
                    .userId(userId)
                    .disasterId(disasterId)
                    .type("external_alert")
                    .message(fullMsg)
                    .readStatus(0)
                    .build());
        } catch (Exception e) {
            System.err.println("[AlertService] DB Log error: " + e.getMessage());
        }
    }
}
