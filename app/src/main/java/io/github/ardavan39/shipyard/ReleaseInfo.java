package io.github.ardavan39.shipyard;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Which build is running and where. The pipeline's smoke test reads this back after a deploy to
 * prove that the new revision, and not an old one, is the one answering.
 */
@ConfigurationProperties(prefix = "release")
public record ReleaseInfo(String version, String commit, String environment) {
}
