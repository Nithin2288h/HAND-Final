package com.reliefsync.api.repositories;

import com.reliefsync.api.models.SafeZone;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface SafeZoneRepository extends JpaRepository<SafeZone, Long> {
    List<SafeZone> findByIsActive(Integer isActive);
}
