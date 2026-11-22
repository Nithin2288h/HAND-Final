package com.reliefsync.api.repositories;

import com.reliefsync.api.models.UserLocation;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserLocationRepository extends JpaRepository<UserLocation, Long> {
}
