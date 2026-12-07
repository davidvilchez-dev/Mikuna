package com.mikuna.backend.delivery.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.Pattern;

/** Cuerpo de {@code complete}: el código de entrega que dicta el cliente. */
@JsonIgnoreProperties(ignoreUnknown = false)
public record CompleteDeliveryRequest(
        @Pattern(regexp = "\\d{4}", message = "El código tiene 4 dígitos") String pin) {
}
