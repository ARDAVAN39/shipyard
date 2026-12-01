package io.github.ardavan39.shipyard;

import static org.hamcrest.Matchers.greaterThanOrEqualTo;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

/** Starts the whole application, the way the container does, with build values set like the image sets them. */
@SpringBootTest(properties = {
        "release.version=1.4.0",
        "release.commit=3f2a9c1",
        "release.environment=staging"
})
@AutoConfigureMockMvc
class InfoControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Test
    void reportsWhichBuildIsRunning() throws Exception {
        mockMvc.perform(get("/api/info"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.service").value("shipyard-service"))
                .andExpect(jsonPath("$.version").value("1.4.0"))
                .andExpect(jsonPath("$.commit").value("3f2a9c1"))
                .andExpect(jsonPath("$.environment").value("staging"))
                .andExpect(jsonPath("$.uptimeSeconds").value(greaterThanOrEqualTo(0)));
    }

    @Test
    void exposesTheProbesThePlatformChecks() throws Exception {
        mockMvc.perform(get("/actuator/health/liveness")).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
        mockMvc.perform(get("/actuator/health/readiness")).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
    }

    @Test
    void doesNotExposeOtherActuatorEndpoints() throws Exception {
        mockMvc.perform(get("/actuator/env")).andExpect(status().isNotFound());
        mockMvc.perform(get("/actuator/beans")).andExpect(status().isNotFound());
    }
}
