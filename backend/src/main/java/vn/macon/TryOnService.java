package vn.macon;

import jakarta.annotation.PostConstruct;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.*;
import java.util.stream.Stream;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.io.ClassPathResource;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import vn.macon.TryOnJob.Status;
import vn.macon.TryOnProvider.ProviderException;

@Service
class TryOnService {
    private static final Logger log = LoggerFactory.getLogger(TryOnService.class);

    private final TryOnJobRepo jobs;
    private final GarmentRepo garments;
    private final TryOnProvider provider;
    private final AppProps props;
    private final ImageCheck imageCheck;
    // 4 workers stays under FASHN's default limit of 6 concurrent predictions.
    private final ExecutorService workers = Executors.newFixedThreadPool(4);
    private final ExecutorService providerCalls = Executors.newVirtualThreadPerTaskExecutor();

    TryOnService(TryOnJobRepo jobs, GarmentRepo garments, TryOnProvider provider, AppProps props) {
        this.jobs = jobs;
        this.garments = garments;
        this.provider = provider;
        this.props = props;
        this.imageCheck = new ImageCheck(props.maxUploadBytes(), props.minImageSide(), props.maxImageSide());
    }

    @PostConstruct
    void createDirs() throws IOException {
        Files.createDirectories(uploadDir());
        Files.createDirectories(resultDir());
        Files.createDirectories(props.storageDir().resolve("garments"));
        log.info("Try-on provider: {}", props.provider());
    }

    Path uploadDir() {
        return props.storageDir().resolve("uploads");
    }

    Path resultDir() {
        return props.storageDir().resolve("results");
    }

    Path upload(UUID id) {
        return uploadDir().resolve(id + ".jpg");
    }

    Path result(UUID id) {
        return resultDir().resolve(id + ".jpg");
    }

    /** Garment photo uploaded by the user for one job; kept as long as the job so history can show it. */
    Path garmentUpload(UUID id) {
        return props.storageDir().resolve("garments").resolve(id + ".jpg");
    }

    /** The garment is either [garmentRaw], the user's own photo of it, or [garmentId] from the catalog. */
    TryOnJob create(Long userId, String key, byte[] raw, String garmentId, byte[] garmentRaw) {
        if (key == null || key.isBlank() || key.length() > 100) throw new ApiException(HttpStatus.BAD_REQUEST, "IDEMPOTENCY_KEY_REQUIRED");
        if (raw == null) throw new ApiException(HttpStatus.BAD_REQUEST, "IMAGE_REQUIRED");
        boolean custom = garmentRaw != null;
        if (!custom && (garmentId == null || garmentId.isBlank())) throw new ApiException(HttpStatus.BAD_REQUEST, "GARMENT_REQUIRED");

        // A replay of the same request returns the job it already created, before any other check can reject it.
        // Half of the garment hash keeps the value inside the 100-character column.
        String requestHash = AuthController.sha256(raw) + ":"
                + (custom ? "u" + AuthController.sha256(garmentRaw).substring(0, 32) : garmentId.strip());
        TryOnJob existing = jobs.findByUserIdAndIdempotencyKey(userId, key).orElse(null);
        if (existing != null) return replay(existing, requestHash);

        Garment garment = null;
        byte[] garmentNormalized = null;
        if (custom) {
            garmentNormalized = imageCheck.normalize(garmentRaw);
        } else {
            garment = parseId(garmentId).flatMap(garments::findById)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "GARMENT_NOT_FOUND"));
            if (!garment.active) throw new ApiException(HttpStatus.CONFLICT, "GARMENT_UNAVAILABLE");
            if (!garmentImage(garment).exists()) throw new ApiException(HttpStatus.CONFLICT, "GARMENT_IMAGE_MISSING");
        }
        byte[] normalized = imageCheck.normalize(raw);

        TryOnJob job = new TryOnJob();
        job.id = UUID.randomUUID();
        job.userId = userId;
        job.garment = garment;
        job.idempotencyKey = key;
        job.requestHash = requestHash;
        try {
            Files.write(upload(job.id), normalized);
            if (custom) Files.write(garmentUpload(job.id), garmentNormalized);
            jobs.saveAndFlush(job);
        } catch (DataIntegrityViolationException e) {
            // A concurrent request with the same key won the unique constraint; hand back its job.
            deleteQuietly(upload(job.id));
            deleteQuietly(garmentUpload(job.id));
            return replay(jobs.findByUserIdAndIdempotencyKey(userId, key).orElseThrow(() -> e), requestHash);
        } catch (IOException | RuntimeException e) {
            deleteQuietly(upload(job.id));
            deleteQuietly(garmentUpload(job.id));
            log.error("Could not create try-on job: {}", e.toString());
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "JOB_CREATE_FAILED");
        }
        Garment catalogGarment = garment;
        workers.execute(() -> run(job.id, catalogGarment));
        return job;
    }

    private static TryOnJob replay(TryOnJob existing, String requestHash) {
        if (!existing.requestHash.equals(requestHash)) throw new ApiException(HttpStatus.CONFLICT, "IDEMPOTENCY_KEY_REUSED");
        return existing;
    }

    private static java.util.Optional<Long> parseId(String value) {
        try {
            return java.util.Optional.of(Long.parseLong(value.strip()));
        } catch (NumberFormatException e) {
            return java.util.Optional.empty();
        }
    }

    private static ClassPathResource garmentImage(Garment garment) {
        return new ClassPathResource("static/garments/" + garment.imageFile);
    }

    private void run(UUID id, Garment garment) {
        if (jobs.transition(id, Status.QUEUED, Status.PROCESSING, null, Instant.now()) == 0) return;
        String error = null;
        try {
            byte[] person = Files.readAllBytes(upload(id));
            byte[] garmentBytes;
            if (garment == null) {
                garmentBytes = Files.readAllBytes(garmentUpload(id));
            } else {
                try (InputStream in = garmentImage(garment).getInputStream()) {
                    garmentBytes = in.readAllBytes();
                }
            }
            Future<byte[]> call = providerCalls.submit(() -> provider.tryOn(person, garmentBytes));
            try {
                Files.write(result(id), call.get(props.jobTimeout().toMillis(), TimeUnit.MILLISECONDS));
            } catch (TimeoutException e) {
                call.cancel(true);
                error = "PROVIDER_TIMEOUT";
            } catch (ExecutionException e) {
                if (e.getCause() instanceof ProviderException p) {
                    error = p.code;
                } else {
                    log.error("Try-on job {} failed: {}", id, e.getCause().toString());
                    error = "PROVIDER_ERROR";
                }
            }
        } catch (Exception e) {
            log.error("Try-on job {} failed: {}", id, e.toString());
            error = "INTERNAL_ERROR";
        } finally {
            deleteQuietly(upload(id)); // the person photo is only kept while the job is being processed
        }
        if (error == null && jobs.transition(id, Status.PROCESSING, Status.COMPLETED, null, Instant.now()) > 0) return;
        // Failed, or the sweep already gave up on this job: no result may be left behind.
        deleteQuietly(result(id));
        jobs.transition(id, Status.PROCESSING, Status.FAILED, error, Instant.now());
    }

    void delete(TryOnJob job) {
        if (!job.status.finished()) throw new ApiException(HttpStatus.CONFLICT, "JOB_NOT_FINISHED");
        remove(job);
    }

    /**
     * Account deletion: removes every job, running ones included. A worker still busy with one of them finds its
     * row gone, so its status updates match nothing and run() deletes the result it wrote.
     * ponytail: a provider call already in flight still finishes (and is billed in fashn mode); cancel it if that matters.
     */
    void deleteAll(Long userId) {
        jobs.findByUserIdOrderByCreatedAtDesc(userId).forEach(this::remove);
    }

    private void remove(TryOnJob job) {
        jobs.delete(job);
        deleteQuietly(result(job.id));
        deleteQuietly(upload(job.id));
        deleteQuietly(garmentUpload(job.id));
    }

    /** Backstop for jobs orphaned by a restart or crash, and for person photos that outlived their job. */
    @Scheduled(fixedDelay = 60_000)
    void sweep() {
        Instant now = Instant.now();
        Instant stuckBefore = now.minus(props.jobTimeout()).minusSeconds(60);
        for (TryOnJob job : jobs.findByStatusInAndUpdatedAtBefore(List.of(Status.QUEUED, Status.PROCESSING), stuckBefore)) {
            if (jobs.transition(job.id, job.status, Status.FAILED, "INTERRUPTED", now) > 0) deleteQuietly(upload(job.id));
        }
        Instant expired = now.minus(props.uploadRetention());
        try (Stream<Path> files = Files.list(uploadDir())) {
            files.filter(f -> {
                try {
                    return Files.getLastModifiedTime(f).toInstant().isBefore(expired);
                } catch (IOException e) {
                    return false;
                }
            }).forEach(TryOnService::deleteQuietly);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private static void deleteQuietly(Path path) {
        try {
            Files.deleteIfExists(path);
        } catch (IOException e) {
            log.warn("Could not delete {}", path.getFileName());
        }
    }
}
