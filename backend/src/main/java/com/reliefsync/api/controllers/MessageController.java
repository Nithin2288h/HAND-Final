package com.reliefsync.api.controllers;

import com.reliefsync.api.models.Message;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.MessageRepository;
import com.reliefsync.api.services.SocketIOService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import lombok.Data;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/messages")
public class MessageController {

    private final MessageRepository messageRepository;
    private final SocketIOService socketIOService;

    public MessageController(MessageRepository messageRepository, SocketIOService socketIOService) {
        this.messageRepository = messageRepository;
        this.socketIOService = socketIOService;
    }

    @GetMapping
    public ResponseEntity<?> getMessages(@RequestParam(defaultValue = "global") String room) {
        try {
            List<Message> messages = messageRepository.findByRoomOrderByCreatedAtAsc(room);
            // Limit to 100
            if (messages.size() > 100) {
                messages = messages.subList(messages.size() - 100, messages.size());
            }
            return ResponseEntity.ok(Map.of("success", true, "messages", messages));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Server error"));
        }
    }

    @PostMapping
    public ResponseEntity<?> sendMessage(HttpServletRequest request, @Valid @RequestBody MessageRequest req) {
        User sender = (User) request.getAttribute("user");
        if (sender == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("success", false, "message", "Authentication required"));
        }

        try {
            String room = req.getRoom() != null ? req.getRoom() : "global";

            // 1. Save to DB
            Message message = messageRepository.save(Message.builder()
                    .senderId(sender.getId())
                    .senderName(sender.getName())
                    .senderRole(sender.getRole())
                    .message(req.getMessage())
                    .room(room)
                    .build());

            // 2. Broadcast via Socket.io with dual key support (snake_case + camelCase)
            Map<String, Object> payload = new java.util.HashMap<>();
            payload.put("id", message.getId());
            payload.put("sender_id", message.getSenderId());
            payload.put("senderId", message.getSenderId());
            payload.put("sender_name", message.getSenderName());
            payload.put("senderName", message.getSenderName());
            payload.put("sender_role", message.getSenderRole());
            payload.put("senderRole", message.getSenderRole());
            payload.put("message", message.getMessage());
            payload.put("room", message.getRoom());
            payload.put("created_at", message.getCreatedAt());
            payload.put("createdAt", message.getCreatedAt());

            socketIOService.broadcast("new_message", payload);

            // 3. Mock FCM notification log (push is omitted as requested)
            System.out.printf("[FCM Chat Mock] Broadcast message: '%s' from %s to all users (excluding sender %d)\n",
                    req.getMessage(), sender.getName(), sender.getId());

            return ResponseEntity.status(HttpStatus.CREATED)
                    .body(Map.of("success", true, "message", message));
            
        } catch (Exception e) {
            System.err.println("Send message error: " + e.getMessage());
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("success", false, "message", "Server error"));
        }
    }

    // DTO
    @Data
    public static class MessageRequest {
        @NotBlank(message = "Message text is required")
        private String message;
        private String room;
    }
}
