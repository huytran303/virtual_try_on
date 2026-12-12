package vn.macon;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/try-ons")
class TryOnController {
    private final TryOnService service;
    private final TryOnJobRepo jobs;

    TryOnController(TryOnService service, TryOnJobRepo jobs) {
        this.service = service;
        this.jobs = jobs;
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    ResponseEntity<TryOnJob.Dto> create(
            @AuthenticationPrincipal Long userId,
            @RequestHeader(value = "Idempotency-Key", required = false) String key,
            @RequestPart(value = "personImage", required = false) MultipartFile personImage,
            @RequestPart(value = "garmentImage", required = false) MultipartFile garmentImage,
            @RequestPart(value = "bottomImage", required = false) MultipartFile bottomImage,
            @RequestParam(defaultValue = "TOP") TryOnJob.Scope scope,
            @RequestParam(value = "garmentId", required = false) String garmentId) throws IOException {
        byte[] raw = personImage == null ? null : personImage.getBytes();
        byte[] garmentRaw = garmentImage == null ? null : garmentImage.getBytes();
        return ResponseEntity.accepted().body(service.create(userId, key, raw, garmentId, garmentRaw, scope,
                bottomImage == null ? null : bottomImage.getBytes()).dto());
    }

    @GetMapping
    List<TryOnJob.Dto> history(@AuthenticationPrincipal Long userId) {
        return jobs.findByUserIdOrderByCreatedAtDesc(userId).stream().map(TryOnJob::dto).toList();
    }

    @GetMapping("/{jobId}")
    TryOnJob.Dto status(@AuthenticationPrincipal Long userId, @PathVariable String jobId) {
        return owned(userId, jobId).dto();
    }

    @GetMapping("/{jobId}/result")
    ResponseEntity<byte[]> result(@AuthenticationPrincipal Long userId, @PathVariable String jobId) throws IOException {
        TryOnJob job = owned(userId, jobId);
        Path file = service.result(job.id);
        if (job.status != TryOnJob.Status.COMPLETED || !Files.exists(file)) {
            throw new ApiException(HttpStatus.NOT_FOUND, "RESULT_NOT_AVAILABLE");
        }
        return ResponseEntity.ok().contentType(MediaType.IMAGE_JPEG)
                .cacheControl(CacheControl.noStore()).body(Files.readAllBytes(file));
    }

    /** The garment photo the owner uploaded for this job; catalog garments are served from /garments instead. */
    @GetMapping("/{jobId}/garment")
    ResponseEntity<byte[]> garment(@AuthenticationPrincipal Long userId, @PathVariable String jobId) throws IOException {
        Path file = service.garmentUpload(owned(userId, jobId).id);
        if (!Files.exists(file)) throw new ApiException(HttpStatus.NOT_FOUND, "GARMENT_IMAGE_MISSING");
        return ResponseEntity.ok().contentType(MediaType.IMAGE_JPEG)
                .cacheControl(CacheControl.noStore()).body(Files.readAllBytes(file));
    }

    @GetMapping("/{jobId}/bottom")
    ResponseEntity<byte[]> bottom(@AuthenticationPrincipal Long userId, @PathVariable String jobId) throws IOException {
        Path file = service.bottomUpload(owned(userId, jobId).id);
        if (!Files.exists(file)) throw new ApiException(HttpStatus.NOT_FOUND, "GARMENT_IMAGE_MISSING");
        return ResponseEntity.ok().contentType(MediaType.IMAGE_JPEG)
                .cacheControl(CacheControl.noStore()).body(Files.readAllBytes(file));
    }

    @DeleteMapping("/{jobId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void delete(@AuthenticationPrincipal Long userId, @PathVariable String jobId) {
        service.delete(owned(userId, jobId));
    }

    record RatingBody(String rating) {}

    /** Body {"rating": "OK" | "NOT_OK" | null}; null clears the rating. */
    @PutMapping("/{jobId}/rating")
    TryOnJob.Dto rate(@AuthenticationPrincipal Long userId, @PathVariable String jobId, @RequestBody RatingBody body) {
        TryOnJob job = owned(userId, jobId);
        TryOnJob.Rating rating;
        try {
            rating = body.rating() == null ? null : TryOnJob.Rating.valueOf(body.rating());
        } catch (IllegalArgumentException e) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "RATING_INVALID");
        }
        if (jobs.rate(job.id, rating) == 0) throw new ApiException(HttpStatus.CONFLICT, "JOB_NOT_COMPLETED");
        job.rating = rating;
        return job.dto();
    }

    /** Every read, write and delete goes through here. Someone else's job looks exactly like a missing one. */
    private TryOnJob owned(Long userId, String jobId) {
        try {
            return jobs.findByIdAndUserId(UUID.fromString(jobId), userId)
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "JOB_NOT_FOUND"));
        } catch (IllegalArgumentException e) {
            throw new ApiException(HttpStatus.NOT_FOUND, "JOB_NOT_FOUND");
        }
    }
}
