package vn.macon;

import jakarta.persistence.*;
import java.time.Instant;

@Entity
@Table(name = "sessions")
class Session {
    /** SHA-256 of the bearer token; the raw token is never stored. */
    @Id
    @Column(length = 64)
    String tokenHash;

    @Column(nullable = false)
    Long userId;

    @Column(nullable = false)
    Instant expiresAt;
}
