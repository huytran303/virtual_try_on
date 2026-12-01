package vn.macon;

import jakarta.persistence.*;
import java.time.Instant;

@Entity
@Table(name = "users")
class User {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    Long id;

    /** Always stored normalized (trimmed, lower case); the unique constraint is the real duplicate guard. */
    @Column(nullable = false, unique = true, length = 254)
    String email;

    @Column(nullable = false)
    String passwordHash;

    @Column(nullable = false)
    Instant createdAt = Instant.now();
}
