package com.reliefsync.api.repositories;

import com.reliefsync.api.models.Resource;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import java.util.List;

public interface ResourceRepository extends JpaRepository<Resource, Long> {
    List<Resource> findByNgoId(Long ngoId);
    List<Resource> findByStatus(String status);
    
    @Query("SELECT COALESCE(SUM(r.quantity), 0) FROM Resource r WHERE r.status = ?1")
    long sumQuantityByStatus(String status);
}
