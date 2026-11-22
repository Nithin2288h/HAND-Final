package com.reliefsync.api.config;

import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import jakarta.annotation.PostConstruct;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;

@Configuration
public class FirebaseConfig {

    private static final Logger logger = LoggerFactory.getLogger(FirebaseConfig.class);
    private static final String FIREBASE_PROJECT_ID = "hand-656a7";

    @Value("${firebase.enabled:false}")
    private boolean firebaseEnabled;

    @Value("${firebase.credentials.path:}")
    private String credentialsPath;

    @PostConstruct
    public void initFirebase() {
        if (!firebaseEnabled) {
            logger.info("[FCM] Firebase push notifications are disabled by default (firebase.enabled=false).");
            return;
        }

        File credentialsFile = null;
        if (credentialsPath != null && !credentialsPath.trim().isEmpty()) {
            credentialsFile = new File(credentialsPath.trim());
        }

        if (credentialsFile == null || !credentialsFile.exists() || !credentialsFile.isFile()) {
            File fallback = new File("C:/Users/bunny/.config/hand/hand-656a7-firebase-adminsdk-fbsvc-daa7c8c201.json");
            if (fallback.exists() && fallback.isFile()) {
                credentialsFile = fallback;
                logger.info("[FCM] Using fallback credentials file at: {}", credentialsFile.getAbsolutePath());
            } else {
                logger.warn("[FCM] ⚠️ Firebase credentials file not found at: {}. FCM will remain inactive.",
                        credentialsFile != null ? credentialsFile.getAbsolutePath() : "null");
                return;
            }
        }

        try {
            if (!FirebaseApp.getApps().isEmpty()) {
                logger.info("[FCM] FirebaseApp is already initialized.");
                return;
            }

            try (InputStream serviceAccount = new FileInputStream(credentialsFile)) {
                FirebaseOptions options = FirebaseOptions.builder()
                        .setCredentials(GoogleCredentials.fromStream(serviceAccount))
                        .setProjectId(FIREBASE_PROJECT_ID)
                        .build();

                FirebaseApp.initializeApp(options);
                logger.info("[FCM] ✅ Firebase Admin SDK initialized successfully for project: {}", FIREBASE_PROJECT_ID);
            }
        } catch (Exception e) {
            logger.error("[FCM] ❌ Error initializing Firebase Admin SDK: {}", e.getMessage(), e);
        }
    }
}

