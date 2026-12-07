package com.mikuna.backend.common.exception;

/** El código de entrega falta, no coincide o está bloqueado por demasiados intentos (409). */
public class DeliveryPinException extends DeliveryConflictException {

    public static final String PIN_INVALID = "DELIVERY_PIN_INVALID";
    public static final String PIN_LOCKED = "DELIVERY_PIN_LOCKED";

    private DeliveryPinException(String code, String message) {
        super(code, message);
    }

    public static DeliveryPinException missing() {
        return new DeliveryPinException(PIN_INVALID, "Pide al cliente su código de entrega");
    }

    public static DeliveryPinException wrong(int attemptsLeft) {
        return new DeliveryPinException(PIN_INVALID, "Código incorrecto. Intentos restantes: " + attemptsLeft);
    }

    public static DeliveryPinException locked() {
        return new DeliveryPinException(PIN_LOCKED, "Demasiados intentos. Espera 5 minutos y vuelve a probar");
    }
}
