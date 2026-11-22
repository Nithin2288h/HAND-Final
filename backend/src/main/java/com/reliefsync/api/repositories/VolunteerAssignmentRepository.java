package com.reliefsync.api.repositories;

import com.reliefsync.api.models.VolunteerAssignment;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface VolunteerAssignmentRepository extends JpaRepository<VolunteerAssignment, Long> {
    List<VolunteerAssignment> findByVolunteerId(Long volunteerId);
    Optional<VolunteerAssignment> findByVolunteerIdAndRequestId(Long volunteerId, Long requestId);
    Optional<VolunteerAssignment> findByVolunteerIdAndEmergencyRequestId(Long volunteerId, Long emergencyRequestId);
    List<VolunteerAssignment> findByRequestId(Long requestId);
    List<VolunteerAssignment> findByEmergencyRequestId(Long emergencyRequestId);
}
