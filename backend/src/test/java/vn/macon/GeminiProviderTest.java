package vn.macon;

import static org.junit.jupiter.api.Assertions.*;

import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;
import vn.macon.TryOnProvider.ProviderException;

/** Runs GeminiProvider against a local fake of the Interactions API; no real request is ever made. */
class GeminiProviderTest {
    private HttpServer server;
    private GeminiProvider provider;
    private final AtomicInteger calls = new AtomicInteger();
    private final AtomicReference<String> requestBody = new AtomicReference<>();
    private final AtomicReference<String> requestKey = new AtomicReference<>();
    private volatile int status = 200;
    private volatile String response = "{\"status\":\"completed\",\"steps\":[{\"type\":\"model_output\",\"content\":["
            + "{\"type\":\"text\",\"text\":\"Here you go\"},"
            + "{\"type\":\"image\",\"mime_type\":\"image/jpeg\",\"data\":\""
            + Base64.getEncoder().encodeToString("RESULT".getBytes(StandardCharsets.UTF_8)) + "\"}]}]}";

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        server.createContext("/v1beta/interactions", ex -> {
            calls.incrementAndGet();
            requestKey.set(ex.getRequestHeaders().getFirst("x-goog-api-key"));
            requestBody.set(new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            if (status != 0) {
                byte[] bytes = response.getBytes(StandardCharsets.UTF_8);
                ex.sendResponseHeaders(status, bytes.length);
                ex.getResponseBody().write(bytes);
            }
            ex.close(); // status 0: drop the connection without answering
        });
        server.start();
        provider = new GeminiProvider("http://localhost:" + server.getAddress().getPort(), "test-key", "test-model",
                new JsonMapper());
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private String failureCode() {
        return assertThrows(ProviderException.class, () -> provider.tryOn(new byte[] {1}, new byte[] {2})).code;
    }

    @Test
    void sendsBothImagesAndDecodesTheResult() throws Exception {
        byte[] result = provider.tryOn(TestImages.jpeg(10, 10), TestImages.image("png", 10, 10));
        assertEquals("RESULT", new String(result, StandardCharsets.UTF_8));
        assertEquals("test-key", requestKey.get());
        var body = new JsonMapper().readTree(requestBody.get());
        assertEquals("test-model", body.path("model").asString());
        assertFalse(body.path("store").asBoolean(true));
        assertEquals("image", body.path("response_format").path("type").asString());
        assertEquals("text", body.path("input").path(0).path("type").asString());
        assertEquals("image/jpeg", body.path("input").path(1).path("mime_type").asString());
        assertEquals("image/png", body.path("input").path(2).path("mime_type").asString());
        assertEquals(1, calls.get());
    }

    @Test
    void mapsQuotaExhaustion() {
        status = 429;
        response = "{\"error\":{\"code\":429,\"status\":\"RESOURCE_EXHAUSTED\",\"message\":\"Quota exceeded\"}}";
        assertEquals("PROVIDER_OUT_OF_CREDITS", failureCode());
        assertEquals(1, calls.get());
    }

    @Test
    void neverResendsWhenTheConnectionDrops() {
        status = 0;
        assertEquals("PROVIDER_UNCERTAIN", failureCode());
        assertEquals(1, calls.get());
    }

    @Test
    void treatsAnswersWithoutAnImageAsFailures() {
        response = "{\"status\":\"completed\",\"steps\":[{\"type\":\"model_output\",\"content\":["
                + "{\"type\":\"text\",\"text\":\"I can't help with that\"}]}]}";
        assertEquals("CONTENT_REJECTED", failureCode());
        response = "{\"status\":\"failed\",\"steps\":[]}";
        assertEquals("PROVIDER_ERROR", failureCode());
        response = "<html>gateway</html>";
        assertEquals("PROVIDER_BAD_RESPONSE", failureCode());
    }

    @Test
    void sendsSeparateGarmentsWithThePersonInOneRequest() throws Exception {
        provider.tryOn(new byte[]{1}, new byte[]{2}, TryOnJob.Scope.SEPARATES, new byte[]{3});
        var input = new JsonMapper().readTree(requestBody.get()).path("input");
        assertEquals(4, input.size());
        assertTrue(input.path(0).path("text").asString().contains("bottoms from image three"));
        for (int i = 1; i <= 3; i++) {
            assertArrayEquals(new byte[]{(byte) i}, Base64.getDecoder().decode(input.path(i).path("data").asString()));
        }
        assertEquals(1, calls.get());
    }
}
