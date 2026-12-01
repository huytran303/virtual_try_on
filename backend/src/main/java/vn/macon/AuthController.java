package vn.macon;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
class AuthController {
    static final int PASSWORD_MIN = 8;
    static final int PASSWORD_MAX = 128;
    static final int EMAIL_MAX = 254;
    private static final Pattern EMAIL = Pattern.compile("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$");

    record Credentials(String email, String password) {}

    record AuthResponse(String token, String email, Instant expiresAt) {}

    record PasswordChange(String currentPassword, String newPassword) {}

    record PasswordConfirm(String password) {}

    private final UserRepo users;
    private final SessionRepo sessions;
    private final PasswordEncoder encoder;
    private final AppProps props;
    private final TryOnService tryOns;
    private final String dummyHash;
    private final SecureRandom random = new SecureRandom();

    AuthController(UserRepo users, SessionRepo sessions, PasswordEncoder encoder, AppProps props, TryOnService tryOns) {
        this.users = users;
        this.sessions = sessions;
        this.encoder = encoder;
        this.props = props;
        this.tryOns = tryOns;
        this.dummyHash = encoder.encode("dummy-password");
    }

    static String normalizeEmail(String email) {
        return email == null ? "" : email.strip().toLowerCase(Locale.ROOT);
    }

    static String sha256(byte[] data) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(data));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    AuthResponse register(@RequestBody Credentials body) {
        String email = normalizeEmail(body.email());
        String password = body.password() == null ? "" : body.password();
        Map<String, String> fields = new LinkedHashMap<>();
        if (email.length() > EMAIL_MAX || !EMAIL.matcher(email).matches()) fields.put("email", "EMAIL_INVALID");
        if (passwordError(password) != null) fields.put("password", passwordError(password));
        if (!fields.isEmpty()) throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", fields);

        User user = new User();
        user.email = email;
        user.passwordHash = encoder.encode(password);
        try {
            users.saveAndFlush(user);
        } catch (DataIntegrityViolationException e) {
            throw new ApiException(HttpStatus.CONFLICT, "EMAIL_TAKEN", Map.of("email", "EMAIL_TAKEN"));
        }
        return issue(user);
    }

    @PostMapping("/login")
    AuthResponse login(@RequestBody Credentials body) {
        String password = body.password() == null ? "" : body.password();
        User user = users.findByEmail(normalizeEmail(body.email())).orElse(null);
        // Hash even for unknown emails so response time does not reveal which accounts exist.
        boolean ok = password.length() <= PASSWORD_MAX
                && encoder.matches(password, user == null ? dummyHash : user.passwordHash);
        if (user == null || !ok) throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS");
        return issue(user);
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void logout(@RequestHeader(HttpHeaders.AUTHORIZATION) String authorization) {
        sessions.deleteById(tokenHash(authorization));
    }

    /** Keeps the calling session and signs out every other device. */
    @PostMapping("/change-password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void changePassword(@AuthenticationPrincipal Long userId,
                        @RequestHeader(HttpHeaders.AUTHORIZATION) String authorization,
                        @RequestBody PasswordChange body) {
        User user = verified(userId, body.currentPassword(), "currentPassword");
        String password = body.newPassword() == null ? "" : body.newPassword();
        String error = passwordError(password);
        if (error != null) throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", Map.of("newPassword", error));
        user.passwordHash = encoder.encode(password);
        users.save(user);
        sessions.deleteByUserIdAndTokenHashNot(userId, tokenHash(authorization));
    }

    /** Sessions go first so the account cannot be used while its jobs and files are being removed. */
    @DeleteMapping("/account")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void deleteAccount(@AuthenticationPrincipal Long userId, @RequestBody PasswordConfirm body) {
        User user = verified(userId, body.password(), "password");
        sessions.deleteByUserId(userId);
        tryOns.deleteAll(userId);
        users.delete(user);
    }

    /** 403 rather than 401: a wrong password here is not an expired session, the app must not log the user out. */
    private User verified(Long userId, String password, String field) {
        User user = users.findById(userId).orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "UNAUTHENTICATED"));
        if (password == null || password.length() > PASSWORD_MAX || !encoder.matches(password, user.passwordHash)) {
            throw new ApiException(HttpStatus.FORBIDDEN, "CURRENT_PASSWORD_WRONG", Map.of(field, "CURRENT_PASSWORD_WRONG"));
        }
        return user;
    }

    private static String passwordError(String password) {
        if (password.length() < PASSWORD_MIN) return "PASSWORD_TOO_SHORT";
        if (password.length() > PASSWORD_MAX) return "PASSWORD_TOO_LONG";
        return null;
    }

    private static String tokenHash(String authorization) {
        return sha256(authorization.substring(7).getBytes(StandardCharsets.UTF_8));
    }

    private AuthResponse issue(User user) {
        byte[] raw = new byte[32];
        random.nextBytes(raw);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        Session session = new Session();
        session.tokenHash = sha256(token.getBytes(StandardCharsets.UTF_8));
        session.userId = user.id;
        session.expiresAt = Instant.now().plus(props.sessionTtl());
        sessions.save(session);
        return new AuthResponse(token, user.email, session.expiresAt);
    }
}
