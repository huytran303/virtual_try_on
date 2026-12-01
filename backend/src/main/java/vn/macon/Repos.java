package vn.macon;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

interface UserRepo extends JpaRepository<User, Long> {
    Optional<User> findByEmail(String email);
}

interface SessionRepo extends JpaRepository<Session, String> {
    @Transactional
    void deleteByExpiresAtBefore(Instant cutoff);

    @Transactional
    void deleteByUserIdAndTokenHashNot(Long userId, String keep);

    @Transactional
    void deleteByUserId(Long userId);
}

interface GarmentRepo extends JpaRepository<Garment, Long> {
    List<Garment> findByActiveTrueOrderById();

    List<Garment> findByActiveTrueAndCategoryOrderById(Garment.Category category);
}

interface TryOnJobRepo extends JpaRepository<TryOnJob, UUID> {
    Optional<TryOnJob> findByIdAndUserId(UUID id, Long userId);

    Optional<TryOnJob> findByUserIdAndIdempotencyKey(Long userId, String idempotencyKey);

    List<TryOnJob> findByUserIdOrderByCreatedAtDesc(Long userId);

    List<TryOnJob> findByStatusInAndUpdatedAtBefore(List<TryOnJob.Status> statuses, Instant cutoff);

    /** Compare-and-set so the worker and the stale-job sweep never overwrite each other. */
    @Modifying(clearAutomatically = true)
    @Transactional
    @Query("update TryOnJob j set j.status = :to, j.errorCode = :error, j.updatedAt = :now where j.id = :id and j.status = :from")
    int transition(UUID id, TryOnJob.Status from, TryOnJob.Status to, String error, Instant now);

    /** Only completed jobs can be rated; an update (not save) so a concurrently deleted job is never re-inserted. */
    @Modifying(clearAutomatically = true)
    @Transactional
    @Query("update TryOnJob j set j.rating = :rating where j.id = :id and j.status = vn.macon.TryOnJob.Status.COMPLETED")
    int rate(UUID id, TryOnJob.Rating rating);
}
