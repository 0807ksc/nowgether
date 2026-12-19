package com.nowgether;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Schema;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
class HealthController {
    @Operation(summary = "서버 상태 확인")
    @GetMapping(value = "/health", produces = MediaType.APPLICATION_JSON_VALUE)
    HealthResponse health() {
        return new HealthResponse(true);
    }

    record HealthResponse(
            @Schema(example = "true", requiredMode = Schema.RequiredMode.REQUIRED)
            boolean ok) {}
}
