package io.github.ardavan39.shipyard;

import java.time.Duration;
import java.time.Instant;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class InfoController {

    private final ReleaseInfo release;
    private final Instant startedAt = Instant.now();

    public InfoController(ReleaseInfo release) {
        this.release = release;
    }

    public record InfoResponse(String service, String version, String commit, String environment, long uptimeSeconds) {
    }

    @GetMapping("/api/info")
    public InfoResponse info() {
        return new InfoResponse(
                "shipyard-service",
                release.version(),
                release.commit(),
                release.environment(),
                Duration.between(startedAt, Instant.now()).toSeconds());
    }
}
