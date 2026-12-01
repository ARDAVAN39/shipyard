package io.github.ardavan39.shipyard;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class ShipyardApplication {

    public static void main(String[] args) {
        SpringApplication.run(ShipyardApplication.class, args);
    }
}
