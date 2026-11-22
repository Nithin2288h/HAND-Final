package com.reliefsync.api.repositories;

import com.reliefsync.api.models.Disaster;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface DisasterRepository extends JpaRepository<Disaster, Long> {
    Page<Disaster> findByStatus(String status, Pageable pageable);
    long countByStatus(String status);
    java.util.List<Disaster> findByTypeAndStatus(String type, String status);
}
