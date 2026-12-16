package vn.macon;

import static org.junit.jupiter.api.Assertions.*;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;
import vn.macon.TryOnProvider.ProviderException;

/** Runs FashnProvider against a local fake of the FASHN API; no real (paid) request is ever made. */
class FashnProviderTest {
    private HttpServer server;
    private FashnProvider provider;
    private final AtomicInteger runCalls = new AtomicInteger();
    private final AtomicInteger statusCalls = new AtomicInteger();
    private final AtomicReference<String> runBody = new AtomicReference<>();
    private final AtomicReference<String> runAuth = new AtomicReference<>();
    private volatile int runStatus = 200;
    private volatile String runResponse = "{\"id\":\"p1\",\"error\":null}";
    private volatile String finalStatus;

    private final AtomicReference<String> previousRun = new AtomicReference<>();

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        String base = "http://localhost:" + server.getAddress().getPort();
        finalStatus = "{\"id\":\"p1\",\"status\":\"completed\",\"output\":[\"" + base + "/out.jpg\"],\"error\":null}";
        server.createContext("/v1/run", ex -> {
            runCalls.incrementAndGet();
            runAuth.set(ex.getRequestHeaders().getFirst("Authorization"));
            previousRun.set(runBody.get());
            runBody.set(new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            if (runStatus == 0) {
                ex.close(); // drop the connection without answering
            } else {
                reply(ex, runStatus, runResponse);
            }
        });
        server.createContext("/v1/status/p1", ex -> reply(ex, 200, statusCalls.incrementAndGet() == 1
                ? "{\"id\":\"p1\",\"status\":\"processing\",\"error\":null}" : finalStatus));
        server.createContext("/out.jpg", ex -> reply(ex, 200, "RESULT"));
        server.start();
        provider = new FashnProvider(base, "test-key", new JsonMapper(), Duration.ofMillis(10));
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private static void reply(HttpExchange ex, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        ex.sendResponseHeaders(status, bytes.length);
        ex.getResponseBody().write(bytes);
        ex.close();
    }

    private String failureCode() {
        return assertThrows(ProviderException.class, () -> provider.tryOn(new byte[] {1}, new byte[] {2})).code;
    }

    @Test
    void sendsOneTopsSampleAndDownloadsTheResult() throws Exception {
        byte[] result = provider.tryOn(TestImages.jpeg(10, 10), TestImages.image("png", 10, 10));
        assertEquals("RESULT", new String(result, StandardCharsets.UTF_8));
        assertEquals("Bearer test-key", runAuth.get());
        var body = new JsonMapper().readTree(runBody.get());
        assertEquals("tryon-max", body.path("model_name").asString());
        var inputs = body.path("inputs");
        assertEquals("balanced", inputs.path("generation_mode").asString());
        assertEquals("2k", inputs.path("resolution").asString());
        assertTrue(inputs.path("prompt").asString().contains("keep them crossed"));
        assertFalse(inputs.has("category"));
        assertEquals("jpeg", body.path("inputs").path("output_format").asString());
        assertTrue(inputs.path("prompt").asString().contains("only the top"));
        assertEquals(1, body.path("inputs").path("num_images").asInt());
        assertTrue(body.path("inputs").path("model_image").asString().startsWith("data:image/jpeg;base64,"));
        assertTrue(body.path("inputs").path("product_image").asString().startsWith("data:image/png;base64,"));
        assertEquals(1, runCalls.get());
        assertEquals(2, statusCalls.get());
    }

    @Test
    void neverResendsThePaidRequestWhenTheConnectionDrops() {
        runStatus = 0;
        assertEquals("PROVIDER_UNCERTAIN", failureCode());
        assertEquals(1, runCalls.get());
    }

    @Test
    void mapsOutOfCredits() {
        runStatus = 429;
        runResponse = "{\"error\":\"OutOfCredits\",\"message\":\"No credits remaining\"}";
        assertEquals("PROVIDER_OUT_OF_CREDITS", failureCode());
        assertEquals(1, runCalls.get());
    }

    @Test
    void mapsPoseErrorToNoPersonDetected() {
        finalStatus = "{\"id\":\"p1\",\"status\":\"failed\",\"error\":{\"name\":\"PoseError\",\"message\":\"x\"}}";
        assertEquals("NO_PERSON_DETECTED", failureCode());
    }

    @Test
    void treatsUnexpectedResponsesAsBadResponse() {
        runResponse = "<html>gateway</html>";
        assertEquals("PROVIDER_BAD_RESPONSE", failureCode());
        runResponse = "{\"error\":null}";
        assertEquals("PROVIDER_BAD_RESPONSE", failureCode());
        runResponse = "{\"id\":\"p1\",\"error\":null}";
        finalStatus = "{\"id\":\"p1\",\"status\":\"completed\",\"output\":[\"https://evil.example/x.jpg\"]}";
        assertEquals("PROVIDER_BAD_RESPONSE", failureCode());
        finalStatus = "{\"id\":\"p1\",\"status\":\"weird\"}";
        assertEquals("PROVIDER_BAD_RESPONSE", failureCode());
    }

    @Test
    void requestsFullOutfitAndChainsTwoPredictionsForSeparates() throws Exception {
        provider.tryOn(new byte[]{1}, new byte[]{2}, TryOnJob.Scope.OUTFIT, null);
        assertTrue(new JsonMapper().readTree(runBody.get()).path("inputs").path("prompt").asString().contains("full outfit"));
        assertEquals(1, runCalls.get());
        provider.tryOn(new byte[]{1}, new byte[]{2}, TryOnJob.Scope.SEPARATES, new byte[]{3});
        var inputs = new JsonMapper().readTree(runBody.get()).path("inputs");
        var first = new JsonMapper().readTree(previousRun.get()).path("inputs");
        assertTrue(first.path("prompt").asString().contains("only the top"));
        assertEquals("png", first.path("output_format").asString());
        assertEquals("jpeg", inputs.path("output_format").asString());
        assertTrue(inputs.path("prompt").asString().contains("only the lower garment"));
        assertEquals("data:image/jpeg;base64,UkVTVUxU", inputs.path("model_image").asString());
        assertEquals(3, runCalls.get());
    }
}
