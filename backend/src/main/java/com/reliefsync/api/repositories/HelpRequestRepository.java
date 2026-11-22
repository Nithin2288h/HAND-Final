package com.reliefsync.api.repositories;

import com.reliefsync.api.models.HelpRequest;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface HelpRequestRepository extends JpaRepository<HelpRequest, Long> {
    List<HelpRequest> findByCitizenId(Long citizenId);
    List<HelpRequest> findByStatus(String status);
    long countByStatus(String status);
}
