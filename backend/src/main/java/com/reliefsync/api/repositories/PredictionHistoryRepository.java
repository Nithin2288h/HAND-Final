package com.reliefsync.api.repositories;

import com.reliefsync.api.models.PredictionHistory;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface PredictionHistoryRepository extends JpaRepository<PredictionHistory, Long> {

    @Query("SELECT p FROM PredictionHistory p WHERE " +
           "(:location IS NULL OR p.city LIKE %:location% OR p.district LIKE %:location% OR p.state LIKE %:location% OR p.country LIKE %:location%) AND " +
           "(:startDate IS NULL OR p.createdAt >= :startDate) AND " +
           "(:endDate IS NULL OR p.createdAt <= :endDate)")
    Page<PredictionHistory> findWithFilters(
            @Param("location") String location,
            @Param("startDate") String startDate,
            @Param("endDate") String endDate,
            Pageable pageable
    );

    // Fetch alerts count or analytics
    long count();
    
    @Query("SELECT COUNT(p) FROM PredictionHistory p WHERE p.floodRisk = 'High'")
    long countHighFloodRisk();
    
    @Query("SELECT COUNT(p) FROM PredictionHistory p WHERE p.cycloneRisk = 'High'")
    long countHighCycloneRisk();
    
    @Query("SELECT COUNT(p) FROM PredictionHistory p WHERE p.fireRisk = 'High'")
    long countHighFireRisk();
    
    @Query("SELECT COUNT(p) FROM PredictionHistory p WHERE p.landslideRisk = 'High'")
    long countHighLandslideRisk();
    
    @Query("SELECT COUNT(p) FROM PredictionHistory p WHERE p.droughtRisk = 'High'")
    long countHighDroughtRisk();

    @Query("SELECT p.createdAt, p.floodProb, p.cycloneProb, p.fireProb, p.landslideProb, p.droughtProb FROM PredictionHistory p ORDER BY p.createdAt DESC")
    List<Object[]> findTrendData(Pageable pageable);
}
