package vn.macon;

import java.util.Map;
import org.springframework.http.HttpStatus;

/** Carries a stable error code the mobile app maps to a Vietnamese message. */
public class ApiException extends RuntimeException {
    final HttpStatus status;
    final String code;
    final Map<String, String> fields;

    public ApiException(HttpStatus status, String code) {
        this(status, code, Map.of());
    }

    public ApiException(HttpStatus status, String code, Map<String, String> fields) {
        super(code);
        this.status = status;
        this.code = code;
        this.fields = fields;
    }
}
