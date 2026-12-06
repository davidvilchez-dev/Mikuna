package com.mikuna.backend.delivery.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

/** Cuerpo de {@code PUT /api/courier/assignment-mode}: {@code AUTO} (te asignamos) o {@code MANUAL} (tú eliges). */
@JsonIgnoreProperties(ignoreUnknown = false)
public record AssignmentModeRequest(
        @NotNull(message = "Indica cómo quieres recibir entregas")
        @Pattern(regexp = "AUTO|MANUAL", message = "El modo debe ser AUTO o MANUAL") String mode) {
}
