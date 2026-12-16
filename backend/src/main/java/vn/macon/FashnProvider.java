package vn.macon;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Base64;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * FASHN Try-On Max (https://docs.fashn.ai/api-reference/tryon-max): POST /v1/run, then poll
 * GET /v1/status/{id}. Each successful prediction costs one credit, and FASHN has no idempotency key, so the
 * paid POST is sent exactly once and is never retried here.
 */
@Component
@ConditionalOnProperty(name = "app.provider", havingValue = "fashn")
class FashnProvider implements TryOnProvider {
    private static final Logger log = LoggerFactory.getLogger(FashnProvider.class);
    static final Duration POLL_INTERVAL = Duration.ofSeconds(2);

    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();
    private final ObjectMapper json;
    private final URI base;
    private final String apiKey;
    private final Duration pollInterval;

    @org.springframework.beans.factory.annotation.Autowired
    FashnProvider(AppProps props, ObjectMapper json) {
        this(props.fashnBaseUrl(), props.fashnApiKey(), json, POLL_INTERVAL);
    }

    FashnProvider(String baseUrl, String apiKey, ObjectMapper json, Duration pollInterval) {
        if (apiKey == null || apiKey.isBlank()) {
            throw new IllegalStateException("TRYON_PROVIDER=fashn requires FASHN_API_KEY");
        }
        this.base = URI.create(baseUrl);
        this.apiKey = apiKey;
        this.json = json;
        this.pollInterval = pollInterval;
    }

    private static final String TOP = "Replace only the top. Keep the original lower garment.";
    private static final String BOTTOM = "Replace only the lower garment. Keep the current top.";
    private static final String OUTFIT = "Wear the full outfit from the product photo, including all clothing layers.";
    private static final String PRESERVE_POSE = """
            Preserve the person's identity, body proportions, exact pose and framing from the model image.
            If arms are crossed, keep them crossed in the same order. Keep elbows, wrists and hands in place.
            Respect the original overlaps and visible fingers as the fabric follows the arms.
            """;

    @Override
    public byte[] tryOn(byte[] personJpeg, byte[] garmentImage, TryOnJob.Scope scope, byte[] bottom) throws InterruptedException {
        return switch (scope) {
            case TOP -> predict(personJpeg, garmentImage, TOP, "jpeg");
            case BOTTOM -> predict(personJpeg, garmentImage, BOTTOM, "jpeg");
            case OUTFIT -> predict(personJpeg, garmentImage, OUTFIT, "jpeg");
            case SEPARATES -> predict(predict(personJpeg, garmentImage, TOP, "png"), bottom, BOTTOM, "jpeg");
        };
    }

    private byte[] predict(byte[] personImage, byte[] garmentImage, String instruction, String outputFormat)
            throws InterruptedException {
        String body = json.writeValueAsString(Map.of(
                "model_name", "tryon-max",
                "inputs", Map.of(
                        "model_image", dataUri(personImage),
                        "product_image", dataUri(garmentImage),
                        "prompt", instruction + " " + PRESERVE_POSE,
                        "num_images", 1,
                        "generation_mode", "balanced",
                        "resolution", "2k",
                        "output_format", outputFormat)));
        HttpResponse<String> run;
        try {
            run = http.send(request("/v1/run").timeout(Duration.ofSeconds(60))
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(body)).build(), HttpResponse.BodyHandlers.ofString());
        } catch (IOException e) {
            // The connection broke before a response arrived, so FASHN may or may not have accepted (and billed)
            // the prediction. Do not resend; the user decides whether to try again.
            log.warn("FASHN run request was interrupted: {}", e.getClass().getSimpleName());
            throw new ProviderException("PROVIDER_UNCERTAIN");
        }
        JsonNode started = parse(run.body());
        if (run.statusCode() / 100 != 2) {
            String error = started.path("error").asString("");
            log.warn("FASHN rejected the run request: HTTP {} {}", run.statusCode(), error);
            throw new ProviderException(switch (error) {
                case "OutOfCredits" -> "PROVIDER_OUT_OF_CREDITS";
                case "RateLimitExceeded", "ConcurrencyLimitExceeded" -> "PROVIDER_BUSY";
                default -> "PROVIDER_ERROR";
            });
        }
        String id = started.path("id").asString("");
        if (id.isBlank()) throw new ProviderException("PROVIDER_BAD_RESPONSE");
        log.info("FASHN accepted prediction {}", id);

        // Polling is a free, safe-to-repeat GET. The loop ends when the job runner interrupts this thread on timeout.
        while (true) {
            Thread.sleep(pollInterval);
            HttpResponse<String> poll;
            try {
                poll = http.send(request("/v1/status/" + id).timeout(Duration.ofSeconds(15)).GET().build(),
                        HttpResponse.BodyHandlers.ofString());
            } catch (IOException e) {
                continue;
            }
            if (poll.statusCode() == 429 || poll.statusCode() >= 500) continue;
            if (poll.statusCode() != 200) throw new ProviderException("PROVIDER_BAD_RESPONSE");
            JsonNode status = parse(poll.body());
            switch (status.path("status").asString("")) {
                case "starting", "in_queue", "processing" -> { }
                case "completed" -> {
                    return download(id, status.path("output").path(0).asString(""));
                }
                case "failed" -> {
                    String name = status.path("error").path("name").asString("");
                    log.warn("FASHN prediction {} failed: {}", id, name);
                    throw new ProviderException(switch (name) {
                        case "PoseError" -> "NO_PERSON_DETECTED";
                        case "ImageLoadError", "InputValidationError" -> "IMAGE_REJECTED";
                        case "ContentModerationError" -> "CONTENT_REJECTED";
                        case "UnavailableError" -> "PROVIDER_BUSY";
                        default -> "PROVIDER_ERROR";
                    });
                }
                default -> throw new ProviderException("PROVIDER_BAD_RESPONSE");
            }
        }
    }

    private byte[] download(String id, String url) throws InterruptedException {
        URI uri;
        try {
            uri = URI.create(url);
        } catch (IllegalArgumentException e) {
            throw new ProviderException("PROVIDER_BAD_RESPONSE");
        }
        // Only fetch from FASHN's own hosts (cdn.fashn.ai, media.fashn.ai) or the configured API host.
        String host = uri.getHost() == null ? "" : uri.getHost();
        if (!host.endsWith(".fashn.ai") && !host.equals(base.getHost())) {
            throw new ProviderException("PROVIDER_BAD_RESPONSE");
        }
        try {
            HttpResponse<byte[]> image = http.send(
                    HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(30)).GET().build(),
                    HttpResponse.BodyHandlers.ofByteArray());
            if (image.statusCode() != 200 || image.body().length == 0) throw new ProviderException("PROVIDER_BAD_RESPONSE");
            return image.body();
        } catch (IOException e) {
            log.warn("Could not download the result of FASHN prediction {}", id);
            throw new ProviderException("PROVIDER_ERROR");
        }
    }

    private HttpRequest.Builder request(String path) {
        return HttpRequest.newBuilder(base.resolve(path)).header("Authorization", "Bearer " + apiKey);
    }

    private JsonNode parse(String body) {
        try {
            return json.readTree(body);
        } catch (RuntimeException e) {
            throw new ProviderException("PROVIDER_BAD_RESPONSE");
        }
    }

    private static String dataUri(byte[] image) {
        boolean png = image.length > 4 && (image[0] & 0xFF) == 0x89 && image[1] == 'P';
        return "data:image/" + (png ? "png" : "jpeg") + ";base64," + Base64.getEncoder().encodeToString(image);
    }
}
