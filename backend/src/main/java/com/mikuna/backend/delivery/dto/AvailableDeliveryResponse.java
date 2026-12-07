package com.mikuna.backend.delivery.dto;

import com.mikuna.backend.delivery.model.Delivery;
import com.mikuna.backend.order.model.Order;
import com.mikuna.backend.order.model.PaymentMethod;
import com.mikuna.backend.restaurant.model.Restaurant;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/**
 * Entrega lista para recoger que un repartidor en modo «elegir» puede tomar: lo justo para decidir (dónde se
 * recoge, hacia dónde va, con ambos puntos en el mapa, cuánto gana por el envío y si debe cobrar). La referencia,
 * el teléfono y el resto del detalle llegan al tomarla.
 */
public record AvailableDeliveryResponse(UUID orderId, String restaurantName, String restaurantAddress,
        String restaurantZone, String deliveryStreet, String deliveryDistrict, BigDecimal deliveryFee,
        BigDecimal cashToCollect, int itemCount, Instant readyAt, Double restaurantLatitude,
        Double restaurantLongitude, Double deliveryLatitude, Double deliveryLongitude) {

    public static AvailableDeliveryResponse of(Order order, Delivery delivery, Restaurant place) {
        int items = order.getLines().stream().mapToInt(line -> line.getQuantity()).sum();
        return new AvailableDeliveryResponse(order.getId(), order.getRestaurantName(),
                place == null ? null : place.getAddress(), place == null ? null : place.getZone(),
                order.getDeliveryStreet(), order.getDeliveryDistrict(), order.getDeliveryFee(),
                order.getPaymentMethod() == PaymentMethod.CASH ? order.getTotal() : null, items,
                delivery.getReadyAt(), place == null ? null : place.getLatitude(),
                place == null ? null : place.getLongitude(), order.getDeliveryLatitude(), order.getDeliveryLongitude());
    }
}
