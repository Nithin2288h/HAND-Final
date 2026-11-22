package com.reliefsync.api.config;

import com.corundumstudio.socketio.SocketIOServer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class SocketIOConfig {

    @Bean
    public SocketIOServer socketIOServer() {
        com.corundumstudio.socketio.Configuration config = new com.corundumstudio.socketio.Configuration();
        config.setHostname("0.0.0.0");
        config.setPort(5001);
        config.setOrigin("*"); // Allow all origins for CORS
        
        // Use WebSockets transport
        config.setTransports(com.corundumstudio.socketio.Transport.WEBSOCKET);
        
        return new SocketIOServer(config);
    }
}
