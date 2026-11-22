package com.reliefsync.api.middleware;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.reliefsync.api.models.User;
import com.reliefsync.api.repositories.UserRepository;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import java.io.IOException;
import java.util.Optional;
import java.util.Set;

@Component
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    private final JwtTokenProvider tokenProvider;
    private final UserRepository userRepository;

    private static final Set<String> PUBLIC_PATHS = Set.of(
            "/",
            "/health",
            "/api/auth/login",
            "/api/auth/register",
            "/api/weather",
            "/api/safety/zones"
    );

    public JwtAuthenticationFilter(JwtTokenProvider tokenProvider, UserRepository userRepository) {
        this.tokenProvider = tokenProvider;
        this.userRepository = userRepository;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain filterChain)
            throws ServletException, IOException {

        // Ensure CORS headers are always present on all responses, including errors and preflight
        response.setHeader("Access-Control-Allow-Origin", "*");
        response.setHeader("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS");
        response.setHeader("Access-Control-Allow-Headers", "*");

        String path = request.getRequestURI();
        String method = request.getMethod();

        // Handle CORS Pre-flight Options Request
        if ("OPTIONS".equalsIgnoreCase(method)) {
            response.setStatus(HttpServletResponse.SC_OK);
            return;
        }

        // Bypass check for public paths
        if (PUBLIC_PATHS.contains(path) || path.startsWith("/api/docs") || path.startsWith("/swagger-ui") || path.startsWith("/assets/") || path.startsWith("/api/assets/")) {
            filterChain.doFilter(request, response);
            return;
        }

        String authHeader = request.getHeader("Authorization");
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            sendError(response, HttpServletResponse.SC_UNAUTHORIZED, "No token provided");
            return;
        }

        String token = authHeader.substring(7);
        try {
            DecodedJWT decoded = tokenProvider.verifyToken(token);
            Long userId = Long.valueOf(decoded.getSubject());

            Optional<User> userOpt = userRepository.findById(userId);
            if (userOpt.isEmpty()) {
                sendError(response, HttpServletResponse.SC_UNAUTHORIZED, "User not found");
                return;
            }

            // Set user in request context attribute
            request.setAttribute("user", userOpt.get());
            filterChain.doFilter(request, response);

        } catch (Exception e) {
            System.err.println("[JWT Filter Error] Path: " + path + " | Msg: " + e.getMessage());
            sendError(response, HttpServletResponse.SC_UNAUTHORIZED, "Invalid or expired token (" + e.getMessage() + ")");
        }
    }

    private void sendError(HttpServletResponse response, int status, String message) throws IOException {
        response.setStatus(status);
        response.setHeader("Access-Control-Allow-Origin", "*");
        response.setHeader("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS");
        response.setHeader("Access-Control-Allow-Headers", "*");
        response.setContentType("application/json");
        response.getWriter().write(String.format("{\"success\":false,\"message\":\"%s\"}", message));
    }
}
