package vn.macon;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "try_on_jobs", uniqueConstraints = @UniqueConstraint(columnNames = {"user_id", "idempotency_key"}))
class TryOnJob {
    enum Status {
        QUEUED, PROCESSING, COMPLETED, FAILED;

        boolean finished() {
            return this == COMPLETED || this == FAILED;
        }
    }

    /** The user's verdict on a completed result: "Ổn" or "Không ổn". */
    enum Rating { OK, NOT_OK }

    @Id
    UUID id;

    @Column(nullable = false)
    Long userId;

    /** Null when the user uploaded their own garment photo (stored per job, see TryOnService.garmentUpload). */
    @ManyToOne
    Garment garment;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    Status status = Status.QUEUED;

    @Column(nullable = false, length = 100)
    String idempotencyKey;

    /** SHA-256 of the person photo plus the garment id or a hash of the uploaded garment photo; detects key reuse for a different request. */
    @Column(nullable = false, length = 100)
    String requestHash;

    enum Scope { TOP, BOTTOM, OUTFIT, SEPARATES }

    @Enumerated(EnumType.STRING)
    Scope scope; // null for jobs created before outfit support

    String errorCode;

    @Enumerated(EnumType.STRING)
    @Column(length = 16)
    Rating rating;

    @Column(nullable = false)
    Instant createdAt = Instant.now();

    @Column(nullable = false)
    Instant updatedAt = Instant.now();

    record Dto(UUID jobId, Status status, String errorCode, Garment.Dto garment, Instant createdAt, Instant updatedAt, String resultUrl,
               Rating rating, Scope scope, String bottomUrl) {}

    Dto dto() {
        // An uploaded garment has no catalog entry: only an image, served to the owner. The app supplies the label.
        Garment.Dto shown = garment != null ? garment.dto()
                : new Garment.Dto(null, null, null, "/api/try-ons/" + id + "/garment", null, null);
        return new Dto(id, status, errorCode, shown, createdAt, updatedAt,
                status == Status.COMPLETED ? "/api/try-ons/" + id + "/result" : null, rating,
                scope == null ? Scope.TOP : scope,
                scope == Scope.SEPARATES ? "/api/try-ons/" + id + "/bottom" : null);
    }
}
