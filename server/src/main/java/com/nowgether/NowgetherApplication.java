package com.nowgether;

import io.swagger.v3.oas.annotations.OpenAPIDefinition;
import io.swagger.v3.oas.annotations.info.Info;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@OpenAPIDefinition(info = @Info(title = "Nowgether API"))
@SpringBootApplication
public class NowgetherApplication {
    public static void main(String[] args) {
        SpringApplication.run(NowgetherApplication.class, args);
    }
}
