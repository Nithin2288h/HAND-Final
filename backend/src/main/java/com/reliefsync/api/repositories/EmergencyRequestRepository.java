package com.reliefsync.api.repositories;

import com.reliefsync.api.models.EmergencyRequest;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface EmergencyRequestRepository extends JpaRepository<EmergencyRequest, Long> {
    List<EmergencyRequest> findByCitizenIdOrderByCreatedAtDesc(Long citizenId);
    List<EmergencyRequest> findByStatus(String status);
}
