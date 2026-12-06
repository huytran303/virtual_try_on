package vn.macon;

import java.nio.file.Path;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("app")
public record AppProps(
        String provider,
        String fashnApiKey,
        String fashnBaseUrl,
        String geminiApiKey,
        String geminiBaseUrl,
        String geminiModel,
        Path storageDir,
        Duration sessionTtl,
        long maxUploadBytes,
        int minImageSide,
        int maxImageSide,
        Duration jobTimeout,
        Duration mockDelay,
        Duration uploadRetention) {}
