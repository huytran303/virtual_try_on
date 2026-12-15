package vn.macon;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import static vn.macon.TestImages.jpeg;

import com.jayway.jsonpath.JsonPath;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Bean;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.RequestBuilder;
import vn.macon.TryOnProvider.ProviderException;

@SpringBootTest
@AutoConfigureMockMvc
class ApiTest {

    interface Behavior {
        byte[] run(byte[] person, byte[] garment) throws InterruptedException;
    }

    static class StubProvider implements TryOnProvider {
        volatile Behavior behavior;
        final AtomicInteger calls = new AtomicInteger();

        @Override
        public byte[] tryOn(byte[] person, byte[] garment, TryOnJob.Scope scope, byte[] bottom) throws InterruptedException {
            calls.incrementAndGet();
            return behavior.run(person, garment);
        }
    }

    @TestConfiguration
    static class Config {
        @Bean
        StubProvider stubProvider() {
            return new StubProvider();
        }
    }

    @Autowired MockMvc mvc;
    @Autowired StubProvider provider;
    @Autowired TryOnService service;
    @Autowired TryOnJobRepo jobs;
    @Autowired GarmentRepo garments;
    @Autowired SessionRepo sessions;
    @Autowired UserRepo users;
    @Autowired GarmentController garmentController;

    @BeforeEach
    void reset() {
        provider.behavior = (person, garment) -> person;
        provider.calls.set(0);
    }

    // ---- helpers ----

    private static String email() {
        return "u" + UUID.randomUUID() + "@example.com";
    }

    private ResultActions auth(String path, String email, String password) throws Exception {
        String body = "{\"email\":\"" + email + "\",\"password\":\"" + password + "\"}";
        return mvc.perform(post("/api/auth/" + path).contentType(MediaType.APPLICATION_JSON).content(body));
    }

    private String register() throws Exception {
        return read(auth("register", email(), "password1").andExpect(status().isCreated()), "$.token");
    }

    private static String read(ResultActions result, String path) throws Exception {
        return JsonPath.read(result.andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8), path).toString();
    }

    private static String bearer(String token) {
        return "Bearer " + token;
    }

    private Long garmentId() {
        return garments.findByActiveTrueOrderById().getFirst().id;
    }

    private RequestBuilder tryOn(String token, String key, byte[] image, Object garmentId) {
        var request = multipart("/api/try-ons");
        if (image != null) request.file(new MockMultipartFile("personImage", "me.jpg", "image/jpeg", image));
        if (garmentId != null) request.param("garmentId", garmentId.toString());
        if (key != null) request.header("Idempotency-Key", key);
        return request.header("Authorization", bearer(token));
    }

    private String create(String token, String key, byte[] image) throws Exception {
        return read(mvc.perform(tryOn(token, key, image, garmentId())).andExpect(status().isAccepted()), "$.jobId");
    }

    private String awaitFinished(String token, String jobId) throws Exception {
        for (int i = 0; i < 100; i++) {
            String status = read(mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(token))), "$.status");
            if (status.equals("COMPLETED") || status.equals("FAILED")) return status;
            Thread.sleep(50);
        }
        return fail("job did not finish");
    }

    // ---- authentication ----

    @Test
    void registerValidatesEmailAndPasswordBoundaries() throws Exception {
        auth("register", "not-an-email", "password1").andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.fields.email").value("EMAIL_INVALID"));
        auth("register", email(), "p".repeat(7)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fields.password").value("PASSWORD_TOO_SHORT"));
        auth("register", email(), "p".repeat(8)).andExpect(status().isCreated());
        auth("register", email(), "p".repeat(9)).andExpect(status().isCreated());
        auth("register", email(), "p".repeat(127)).andExpect(status().isCreated());
        auth("register", email(), "p".repeat(128)).andExpect(status().isCreated());
        auth("register", email(), "p".repeat(129)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fields.password").value("PASSWORD_TOO_LONG"));
    }

    @Test
    void emailIsUniqueAfterNormalization() throws Exception {
        String email = email();
        auth("register", email, "password1").andExpect(status().isCreated());
        auth("register", "  " + email.toUpperCase() + " ", "password1").andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("EMAIL_TAKEN"))
                .andExpect(jsonPath("$.fields.email").value("EMAIL_TAKEN"));
        auth("login", " " + email.toUpperCase(), "password1").andExpect(status().isOk())
                .andExpect(jsonPath("$.email").value(email));
        auth("login", email, "password2").andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
        auth("login", email(), "password1").andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }

    @Test
    void protectedApisNeedALiveSession() throws Exception {
        mvc.perform(get("/api/garments")).andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(29));
        for (String category : java.util.List.of("MEN_OUTFIT", "WOMEN_OUTFIT")) {
            mvc.perform(get("/api/garments").param("category", category))
                    .andExpect(jsonPath("$.length()").value(10));
        }
        mvc.perform(get("/api/garments").param("category", "POLO")).andExpect(jsonPath("$.length()").value(3));
        mvc.perform(get("/api/try-ons")).andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
        mvc.perform(get("/api/try-ons").header("Authorization", "Bearer nope")).andExpect(status().isUnauthorized());

        String token = register();
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(token))).andExpect(status().isOk());

        // The session expires in the middle of a flow.
        Session session = sessions.findById(AuthController.sha256(token.getBytes(StandardCharsets.UTF_8))).orElseThrow();
        session.expiresAt = Instant.now().minusSeconds(1);
        sessions.save(session);
        mvc.perform(tryOn(token, "k1", jpeg(300, 400), garmentId())).andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
        assertEquals(0, provider.calls.get());

        String other = register();
        mvc.perform(post("/api/auth/logout").header("Authorization", bearer(other))).andExpect(status().isNoContent());
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(other))).andExpect(status().isUnauthorized());
    }

    // ---- ownership ----

    @Test
    void onlyTheOwnerCanReadOrDeleteAJob() throws Exception {
        String owner = register(), stranger = register();
        String jobId = create(owner, "k1", jpeg(300, 400));
        assertEquals("COMPLETED", awaitFinished(owner, jobId));

        for (var request : List.of(get("/api/try-ons/" + jobId), get("/api/try-ons/" + jobId + "/result"), delete("/api/try-ons/" + jobId))) {
            mvc.perform(request.header("Authorization", bearer(stranger))).andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.code").value("JOB_NOT_FOUND"));
        }
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(stranger))).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(get("/api/try-ons/" + jobId + "/result")).andExpect(status().isUnauthorized());

        mvc.perform(get("/api/try-ons").header("Authorization", bearer(owner)))
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].jobId").value(jobId))
                .andExpect(jsonPath("$[0].resultUrl").value("/api/try-ons/" + jobId + "/result"));
        mvc.perform(get("/api/try-ons/" + jobId + "/result").header("Authorization", bearer(owner)))
                .andExpect(status().isOk()).andExpect(content().contentType(MediaType.IMAGE_JPEG));

        // Still there after the stranger's delete attempt; gone, with its file, after the owner's.
        Path result = service.result(UUID.fromString(jobId));
        assertTrue(Files.exists(result));
        mvc.perform(delete("/api/try-ons/" + jobId).header("Authorization", bearer(owner))).andExpect(status().isNoContent());
        assertFalse(Files.exists(result));
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(owner))).andExpect(status().isNotFound());
        mvc.perform(get("/api/try-ons/not-a-uuid").header("Authorization", bearer(owner))).andExpect(status().isNotFound());
    }

    @Test
    void uploadedGarmentPhotoIsUsedAndStaysPrivateToItsOwner() throws Exception {
        String owner = register(), stranger = register();
        byte[][] seen = new byte[1][];
        provider.behavior = (person, garment) -> {
            seen[0] = garment;
            return person;
        };
        var request = multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", "me.jpg", "image/jpeg", jpeg(300, 400)))
                .file(new MockMultipartFile("garmentImage", "shirt.png", "image/png", TestImages.image("png", 320, 260)))
                .header("Idempotency-Key", "own-1").header("Authorization", bearer(owner));
        String jobId = read(mvc.perform(request).andExpect(status().isAccepted())
                .andExpect(jsonPath("$.garment.id").isEmpty()), "$.jobId");
        assertEquals("COMPLETED", awaitFinished(owner, jobId));

        // The provider got the uploaded photo, re-encoded as JPEG like every other upload.
        Path stored = service.garmentUpload(UUID.fromString(jobId));
        assertArrayEquals(Files.readAllBytes(stored), seen[0]);
        assertEquals((byte) 0xFF, seen[0][0]);

        String url = "/api/try-ons/" + jobId + "/garment";
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(owner)))
                .andExpect(jsonPath("$.garment.imageUrl").value(url));
        mvc.perform(get(url).header("Authorization", bearer(owner)))
                .andExpect(status().isOk()).andExpect(content().contentType(MediaType.IMAGE_JPEG));
        mvc.perform(get(url).header("Authorization", bearer(stranger))).andExpect(status().isNotFound());
        mvc.perform(get(url)).andExpect(status().isUnauthorized());

        // Same key with another garment photo is a different request; a bad garment photo is rejected like a bad person photo.
        expectError(multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", "me.jpg", "image/jpeg", jpeg(300, 400)))
                .file(new MockMultipartFile("garmentImage", "other.jpg", "image/jpeg", jpeg(321, 260)))
                .header("Idempotency-Key", "own-1").header("Authorization", bearer(owner)), 409, "IDEMPOTENCY_KEY_REUSED");
        expectError(multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", "me.jpg", "image/jpeg", jpeg(300, 400)))
                .file(new MockMultipartFile("garmentImage", "tiny.jpg", "image/jpeg", jpeg(100, 100)))
                .header("Idempotency-Key", "own-2").header("Authorization", bearer(owner)), 400, "IMAGE_TOO_SMALL");

        mvc.perform(delete("/api/try-ons/" + jobId).header("Authorization", bearer(owner))).andExpect(status().isNoContent());
        assertFalse(Files.exists(stored));
    }

    // ---- invalid uploads and catalog edge cases ----

    @Test
    void rejectsInvalidUploadsWithoutCreatingJobs() throws Exception {
        String token = register();
        long before = jobs.count();
        byte[] heic = {0, 0, 0, 24, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c', 0, 0, 0, 0};
        byte[] tooBig = new byte[10_485_761];

        expectError(tryOn(token, "k", null, garmentId()), 400, "IMAGE_REQUIRED");
        expectError(tryOn(token, "k", new byte[0], garmentId()), 400, "IMAGE_EMPTY");
        expectError(tryOn(token, "k", "plain text in a .jpg".getBytes(), garmentId()), 415, "IMAGE_FORMAT_UNSUPPORTED");
        expectError(tryOn(token, "k", heic, garmentId()), 415, "HEIC_NOT_SUPPORTED");
        expectError(tryOn(token, "k", java.util.Arrays.copyOf(jpeg(300, 400), 100), garmentId()), 400, "IMAGE_CORRUPT");
        expectError(tryOn(token, "k", tooBig, garmentId()), 413, "IMAGE_TOO_LARGE");
        expectError(tryOn(token, "k", jpeg(255, 400), garmentId()), 400, "IMAGE_TOO_SMALL");
        expectError(tryOn(token, null, jpeg(300, 400), garmentId()), 400, "IDEMPOTENCY_KEY_REQUIRED");

        expectError(tryOn(token, "k", jpeg(300, 400), null), 400, "GARMENT_REQUIRED");
        expectError(tryOn(token, "k", jpeg(300, 400), 999_999), 404, "GARMENT_NOT_FOUND");
        expectError(tryOn(token, "k", jpeg(300, 400), "abc"), 404, "GARMENT_NOT_FOUND");

        Garment hidden = new Garment("Hidden", Garment.Category.POLO, "polo-green.jpg");
        hidden.active = false;
        garments.save(hidden);
        expectError(tryOn(token, "k", jpeg(300, 400), hidden.id), 409, "GARMENT_UNAVAILABLE");
        Garment noImage = garments.save(new Garment("No image", Garment.Category.POLO, "missing.jpg"));
        expectError(tryOn(token, "k", jpeg(300, 400), noImage.id), 409, "GARMENT_IMAGE_MISSING");
        garments.delete(noImage);
        garments.delete(hidden);

        assertEquals(before, jobs.count());
        assertEquals(0, provider.calls.get());
    }

    private void expectError(RequestBuilder request, int status, String code) throws Exception {
        mvc.perform(request).andExpect(status().is(status)).andExpect(jsonPath("$.code").value(code));
    }

    @Test
    void storageFailureLeavesNoJobBehind() throws Exception {
        String token = register();
        long before = jobs.count();
        Path uploads = service.uploadDir(), aside = uploads.resolveSibling("uploads-aside");
        Files.move(uploads, aside);
        Files.createFile(uploads); // a plain file where the directory should be makes every write fail
        try {
            expectError(tryOn(token, "k1", jpeg(300, 400), garmentId()), 503, "JOB_CREATE_FAILED");
        } finally {
            Files.delete(uploads);
            Files.move(aside, uploads);
        }
        assertEquals(before, jobs.count());
        // The same key works once storage is back.
        assertEquals("COMPLETED", awaitFinished(token, create(token, "k1", jpeg(300, 400))));
    }

    // ---- duplicate submissions ----

    @Test
    void sameKeyAndContentReturnsTheExistingJob() throws Exception {
        String token = register();
        byte[] image = jpeg(300, 400);
        String first = create(token, "k1", image);
        String retry = create(token, "k1", image); // e.g. the app resends after a timeout
        assertEquals(first, retry);
        assertEquals("COMPLETED", awaitFinished(token, first));
        assertEquals(first, create(token, "k1", image)); // still the same job after it finished
        assertEquals(1, provider.calls.get());
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(token))).andExpect(jsonPath("$.length()").value(1));

        // Same key, different content: refuse rather than guess.
        expectError(tryOn(token, "k1", jpeg(301, 400), garmentId()), 409, "IDEMPOTENCY_KEY_REUSED");
        Long otherGarment = garments.findByActiveTrueOrderById().get(1).id;
        expectError(tryOn(token, "k1", image, otherGarment), 409, "IDEMPOTENCY_KEY_REUSED");

        // Keys are scoped to the account: another user may use the same key.
        String other = register();
        assertNotEquals(first, create(other, "k1", image));
    }

    @Test
    void rapidDoubleTapCreatesOneJob() throws Exception {
        String token = register();
        byte[] image = jpeg(300, 400);
        CountDownLatch go = new CountDownLatch(1);
        List<String> ids = new java.util.concurrent.CopyOnWriteArrayList<>();
        List<Thread> threads = new java.util.ArrayList<>();
        for (int i = 0; i < 4; i++) {
            threads.add(Thread.startVirtualThread(() -> {
                try {
                    go.await();
                    ids.add(create(token, "tap", image));
                } catch (Exception e) {
                    throw new RuntimeException(e);
                }
            }));
        }
        go.countDown();
        for (Thread t : threads) t.join();
        assertEquals(4, ids.size());
        assertEquals(1, ids.stream().distinct().count());
        assertEquals("COMPLETED", awaitFinished(token, ids.getFirst()));
        assertEquals(1, provider.calls.get());
    }

    // ---- provider failures ----

    @Test
    void slowProviderTimesOutAndCleansUp() throws Exception {
        AtomicBoolean interrupted = new AtomicBoolean();
        provider.behavior = (person, garment) -> {
            try {
                Thread.sleep(30_000);
            } catch (InterruptedException e) {
                interrupted.set(true);
                throw e;
            }
            return person;
        };
        String token = register();
        String jobId = create(token, "k1", jpeg(300, 400)); // app.job-timeout is 1s in tests
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(token)))
                .andExpect(jsonPath("$.status").value(org.hamcrest.Matchers.oneOf("QUEUED", "PROCESSING")));

        assertEquals("FAILED", awaitFinished(token, jobId));
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(token)))
                .andExpect(jsonPath("$.errorCode").value("PROVIDER_TIMEOUT"))
                .andExpect(jsonPath("$.resultUrl").doesNotExist());
        expectError(get("/api/try-ons/" + jobId + "/result").header("Authorization", bearer(token)), 404, "RESULT_NOT_AVAILABLE");
        assertTrue(interrupted.get(), "the provider call should be cancelled");
        assertFalse(Files.exists(service.upload(UUID.fromString(jobId))), "person photo should be deleted");
        assertFalse(Files.exists(service.result(UUID.fromString(jobId))));
        assertEquals(1, provider.calls.get(), "a timed-out job must not be retried automatically");

        // The user may retry on their own with a new key.
        provider.behavior = (person, garment) -> person;
        assertEquals("COMPLETED", awaitFinished(token, create(token, "k2", jpeg(300, 400))));
    }

    @Test
    void providerErrorCodesReachTheClient() throws Exception {
        String token = register();
        int n = 0;
        for (String code : List.of("NO_PERSON_DETECTED", "PROVIDER_OUT_OF_CREDITS", "PROVIDER_UNCERTAIN", "PROVIDER_BAD_RESPONSE")) {
            provider.behavior = (person, garment) -> {
                throw new ProviderException(code);
            };
            String jobId = create(token, "k" + n++, jpeg(300, 400));
            assertEquals("FAILED", awaitFinished(token, jobId));
            mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(token)))
                    .andExpect(jsonPath("$.errorCode").value(code));
        }
        provider.behavior = (person, garment) -> {
            throw new IllegalStateException("boom");
        };
        String jobId = create(token, "crash", jpeg(300, 400));
        assertEquals("FAILED", awaitFinished(token, jobId));
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(token)))
                .andExpect(jsonPath("$.errorCode").value("PROVIDER_ERROR"));
    }

    @Test
    void runningJobCannotBeDeleted() throws Exception {
        CountDownLatch release = new CountDownLatch(1);
        provider.behavior = (person, garment) -> {
            release.await(900, TimeUnit.MILLISECONDS);
            return person;
        };
        String token = register();
        String jobId = create(token, "k1", jpeg(300, 400));
        expectError(delete("/api/try-ons/" + jobId).header("Authorization", bearer(token)), 409, "JOB_NOT_FINISHED");
        release.countDown();
        assertEquals("COMPLETED", awaitFinished(token, jobId));
        mvc.perform(delete("/api/try-ons/" + jobId).header("Authorization", bearer(token))).andExpect(status().isNoContent());
    }

    // ---- garment details ----

    @Test
    void garmentsCarryDescriptionAndMaterialAndOldRowsAreFilledIn() throws Exception {
        mvc.perform(get("/api/garments"))
                .andExpect(jsonPath("$[0].description").isNotEmpty())
                .andExpect(jsonPath("$[0].material").isNotEmpty());

        // A row from before the columns existed (ddl-auto adds them as NULL) gets the seed text on the next start.
        Garment old = garments.save(new Garment("Polo xám", Garment.Category.POLO, "polo-green.jpg"));
        garmentController.seedGarments().run();
        Garment filled = garments.findById(old.id).orElseThrow();
        assertNotNull(filled.description);
        assertNotNull(filled.material);
        garments.delete(filled);
    }

    // ---- account ----

    private ResultActions changePassword(String token, String current, String next) throws Exception {
        String body = "{\"currentPassword\":\"" + current + "\",\"newPassword\":\"" + next + "\"}";
        return mvc.perform(post("/api/auth/change-password").header("Authorization", bearer(token))
                .contentType(MediaType.APPLICATION_JSON).content(body));
    }

    private ResultActions deleteAccount(String token, String password) throws Exception {
        return mvc.perform(delete("/api/auth/account").header("Authorization", bearer(token))
                .contentType(MediaType.APPLICATION_JSON).content("{\"password\":\"" + password + "\"}"));
    }

    @Test
    void changePasswordChecksTheCurrentOneAndSignsOutOtherDevices() throws Exception {
        String email = email();
        String phone = read(auth("register", email, "password1"), "$.token");
        String laptop = read(auth("login", email, "password1"), "$.token");

        changePassword(phone, "wrong-password", "p".repeat(8)).andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("CURRENT_PASSWORD_WRONG"))
                .andExpect(jsonPath("$.fields.currentPassword").value("CURRENT_PASSWORD_WRONG"));
        changePassword(phone, "password1", "p".repeat(7)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fields.newPassword").value("PASSWORD_TOO_SHORT"));
        changePassword(phone, "password1", "p".repeat(129)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fields.newPassword").value("PASSWORD_TOO_LONG"));
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(laptop))).andExpect(status().isOk());

        changePassword(phone, "password1", "p".repeat(128)).andExpect(status().isNoContent());
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(laptop))).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(phone))).andExpect(status().isOk());
        changePassword(phone, "p".repeat(128), "p".repeat(8)).andExpect(status().isNoContent());

        auth("login", email, "password1").andExpect(status().isUnauthorized());
        auth("login", email, "p".repeat(128)).andExpect(status().isUnauthorized());
        auth("login", email, "p".repeat(8)).andExpect(status().isOk());
        mvc.perform(post("/api/auth/change-password").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void deleteAccountRemovesUserSessionsJobsAndFilesEvenWithARunningJob() throws Exception {
        String email = email();
        String token = read(auth("register", email, "password1"), "$.token");
        Long userId = sessions.findById(AuthController.sha256(token.getBytes(StandardCharsets.UTF_8))).orElseThrow().userId;
        String done = create(token, "k1", jpeg(300, 400));
        assertEquals("COMPLETED", awaitFinished(token, done));

        CountDownLatch started = new CountDownLatch(1), release = new CountDownLatch(1), returned = new CountDownLatch(1);
        provider.behavior = (person, garment) -> {
            started.countDown();
            release.await(900, TimeUnit.MILLISECONDS);
            returned.countDown();
            return person;
        };
        String running = create(token, "k2", jpeg(300, 400));
        assertTrue(started.await(2, TimeUnit.SECONDS));

        deleteAccount(token, "wrong-password").andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("CURRENT_PASSWORD_WRONG"));
        assertEquals(2, jobs.findByUserIdOrderByCreatedAtDesc(userId).size());

        deleteAccount(token, "password1").andExpect(status().isNoContent());
        assertTrue(users.findById(userId).isEmpty());
        assertTrue(jobs.findByUserIdOrderByCreatedAtDesc(userId).isEmpty());
        assertFalse(Files.exists(service.result(UUID.fromString(done))));
        assertFalse(Files.exists(service.upload(UUID.fromString(running))));
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(token))).andExpect(status().isUnauthorized());
        auth("login", email, "password1").andExpect(status().isUnauthorized());

        // The worker finishes after the account is gone and must not leave its result behind.
        release.countDown();
        assertTrue(returned.await(2, TimeUnit.SECONDS));
        Thread.sleep(300);
        assertFalse(Files.exists(service.result(UUID.fromString(running))));
        assertTrue(jobs.findById(UUID.fromString(running)).isEmpty());

        auth("register", email, "password1").andExpect(status().isCreated()); // the email is free again
    }

    // ---- rating ----

    private ResultActions rate(String token, String jobId, String rating) throws Exception {
        String value = rating == null ? "null" : "\"" + rating + "\"";
        return mvc.perform(put("/api/try-ons/" + jobId + "/rating").header("Authorization", bearer(token))
                .contentType(MediaType.APPLICATION_JSON).content("{\"rating\":" + value + "}"));
    }

    @Test
    void onlyTheOwnerCanRateACompletedJob() throws Exception {
        String owner = register(), stranger = register();
        String jobId = create(owner, "k1", jpeg(300, 400));
        assertEquals("COMPLETED", awaitFinished(owner, jobId));

        rate(owner, jobId, "OK").andExpect(status().isOk()).andExpect(jsonPath("$.rating").value("OK"));
        rate(stranger, jobId, "NOT_OK").andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("JOB_NOT_FOUND"));
        rate(owner, jobId, "MAYBE").andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("RATING_INVALID"));
        mvc.perform(get("/api/try-ons/" + jobId).header("Authorization", bearer(owner))).andExpect(jsonPath("$.rating").value("OK"));
        rate(owner, jobId, "NOT_OK").andExpect(jsonPath("$.rating").value("NOT_OK"));
        rate(owner, jobId, null).andExpect(status().isOk()).andExpect(jsonPath("$.rating").doesNotExist());
        mvc.perform(get("/api/try-ons").header("Authorization", bearer(owner))).andExpect(jsonPath("$[0].rating").doesNotExist());

        // Running and failed jobs have nothing to rate.
        CountDownLatch release = new CountDownLatch(1);
        provider.behavior = (person, garment) -> {
            release.await(900, TimeUnit.MILLISECONDS);
            throw new ProviderException("NO_PERSON_DETECTED");
        };
        String failing = create(owner, "k2", jpeg(300, 400));
        rate(owner, failing, "OK").andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("JOB_NOT_COMPLETED"));
        release.countDown();
        assertEquals("FAILED", awaitFinished(owner, failing));
        rate(owner, failing, "OK").andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("JOB_NOT_COMPLETED"));
    }

    @Test
    void catalogOutfitUsesFullBodyScope() throws Exception {
        String owner = register();
        var outfit = garments.findByActiveTrueAndCategoryOrderById(Garment.Category.MEN_OUTFIT).getFirst();
        String id = read(mvc.perform(multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", jpeg(300, 450)))
                .param("garmentId", outfit.id.toString()).param("scope", "OUTFIT")
                .header("Idempotency-Key", "catalog-set").header("Authorization", bearer(owner)))
                .andExpect(status().isAccepted()).andExpect(jsonPath("$.scope").value("OUTFIT")), "$.jobId");
        assertEquals("COMPLETED", awaitFinished(owner, id));
    }

    @Test
    void outfitRequiresBothReferencesAndProtectsTheSecondUpload() throws Exception {
        String owner = register(), stranger = register();
        var request = multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", jpeg(300, 450)))
                .file(new MockMultipartFile("garmentImage", jpeg(310, 310)))
                .param("scope", "SEPARATES")
                .header("Idempotency-Key", "set").header("Authorization", bearer(owner));
        expectError(request, 400, "REQUEST_INVALID");
        request.file(new MockMultipartFile("bottomImage", jpeg(330, 400)));
        String id = read(mvc.perform(request).andExpect(status().isAccepted())
                .andExpect(jsonPath("$.scope").value("SEPARATES")), "$.jobId");
        assertEquals("COMPLETED", awaitFinished(owner, id));
        String url = "/api/try-ons/" + id + "/bottom";
        mvc.perform(get(url).header("Authorization", bearer(owner))).andExpect(status().isOk());
        mvc.perform(get(url).header("Authorization", bearer(stranger))).andExpect(status().isNotFound());
        expectError(multipart("/api/try-ons")
                .file(new MockMultipartFile("personImage", jpeg(300, 450)))
                .file(new MockMultipartFile("garmentImage", jpeg(310, 310)))
                .file(new MockMultipartFile("bottomImage", jpeg(350, 450)))
                .param("scope", "SEPARATES")
                .header("Idempotency-Key", "set").header("Authorization", bearer(owner)), 409, "IDEMPOTENCY_KEY_REUSED");
        mvc.perform(delete("/api/try-ons/" + id).header("Authorization", bearer(owner))).andExpect(status().isNoContent());
        assertFalse(Files.exists(service.bottomUpload(UUID.fromString(id))));
    }
}
