package com.mikuna.backend.order.dto;

import com.mikuna.backend.order.model.Order;
import com.mikuna.backend.payment.model.PaymentStatus;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** Pedido tal como lo ve el restaurante propietario: estado, líneas, entrega, importes y estado del pago. */
public record RestaurantOrderResponse(UUID id, String status, List<Line> lines,
        OrderResponse.Delivery delivery, OrderResponse.Totals totals, PaymentInfo payment, Instant createdAt,
        OrderResponse.Options options, Instant expiresAt, Long secondsToExpire) {

    public record PaymentInfo(String method, String status) {
    }

    /** Línea del pedido con la foto actual del plato (puede faltar si el plato no tiene imagen o ya no existe). */
    public record Line(UUID productId, String name, String imageUrl, BigDecimal unitPrice, int quantity,
            BigDecimal lineTotal) {
    }

    public static RestaurantOrderResponse of(Order order, PaymentStatus paymentStatus, Instant now,
            Map<UUID, String> images) {
        OrderResponse full = OrderResponse.of(order, paymentStatus, now);
        List<Line> lines = full.lines().stream().map(line -> new Line(line.productId(), line.name(),
                images.get(line.productId()), line.unitPrice(), line.quantity(), line.lineTotal())).toList();
        // La referencia sirve para encontrar la casa: solo la reciben el cliente y quien reparte.
        OrderResponse.Delivery delivery = full.delivery();
        OrderResponse.Delivery place = new OrderResponse.Delivery(delivery.label(), delivery.street(),
                delivery.district(), null, delivery.contactPhone());
        return new RestaurantOrderResponse(full.id(), full.status(), lines, place, full.totals(),
                new PaymentInfo(full.payment().method(), paymentStatus.name()), full.createdAt(),
                full.options(), full.expiresAt(), full.secondsToExpire());
    }
}
