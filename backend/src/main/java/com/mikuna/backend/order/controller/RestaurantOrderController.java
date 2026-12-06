package com.mikuna.backend.order.controller;

import com.mikuna.backend.catalog.model.Product;
import com.mikuna.backend.catalog.repository.ProductRepository;
import com.mikuna.backend.common.exception.OrderConflictException;
import com.mikuna.backend.common.exception.RegistrationValidationException;
import com.mikuna.backend.common.security.AccountPrincipal;
import com.mikuna.backend.order.dto.DecisionRequest;
import com.mikuna.backend.order.dto.RestaurantOrderResponse;
import com.mikuna.backend.order.model.OrderStatus;
import com.mikuna.backend.order.model.Order;
import com.mikuna.backend.order.repository.OrderRepository;
import com.mikuna.backend.order.service.OrderStatusService;
import com.mikuna.backend.restaurant.model.Restaurant;
import com.mikuna.backend.restaurant.repository.RestaurantRepository;
import jakarta.validation.Valid;
import java.time.Clock;
import java.time.Instant;
import java.util.EnumSet;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Pedidos del restaurante propio (protegido, rol RESTAURANT). El restaurante sale del token. */
@RestController
@RequestMapping("/api/restaurant/orders")
public class RestaurantOrderController {

    /** ASSIGNED sigue en el local hasta que el repartidor lo recoge: el restaurante debe seguir viéndolo. */
    private static final Set<OrderStatus> LISTABLE = EnumSet.of(OrderStatus.PENDING, OrderStatus.ACCEPTED,
            OrderStatus.PREPARING, OrderStatus.READY, OrderStatus.ASSIGNED);

    private final OrderStatusService service;
    private final Clock clock;
    private final ProductRepository products;
    private final OrderRepository orders;
    private final RestaurantRepository restaurants;

    public RestaurantOrderController(OrderStatusService service, Clock clock, ProductRepository products,
            OrderRepository orders, RestaurantRepository restaurants) {
        this.service = service;
        this.clock = clock;
        this.products = products;
        this.orders = orders;
        this.restaurants = restaurants;
    }

    @GetMapping
    public List<RestaurantOrderResponse> list(@AuthenticationPrincipal AccountPrincipal principal,
            @RequestParam(name = "status", defaultValue = "PENDING") String status) {
        List<OrderStatusService.Result> results = service.list(principal.id(), parse(status));
        Map<UUID, String> images = images(results.stream().map(OrderStatusService.Result::order).toList());
        return results.stream().map(result -> response(result, images)).toList();
    }

    /** Pedidos pendientes de cada sucursal de la cuenta (id de la sucursal → cantidad), para avisar en el selector. */
    @GetMapping("/pending-counts")
    public Map<UUID, Long> pendingCounts(@AuthenticationPrincipal AccountPrincipal principal) {
        List<UUID> ids = restaurants.findByOwnerIdOrderBySubmittedAtAsc(principal.id()).stream()
                .map(Restaurant::getId).toList();
        Map<UUID, Long> counts = new HashMap<>();
        if (!ids.isEmpty()) {
            for (Object[] row : orders.countByRestaurantAndStatus(ids, OrderStatus.PENDING)) {
                counts.put((UUID) row[0], (Long) row[1]);
            }
        }
        return counts;
    }

    @GetMapping("/{id}")
    public RestaurantOrderResponse get(@AuthenticationPrincipal AccountPrincipal principal, @PathVariable UUID id) {
        return response(service.get(principal.id(), id));
    }

    /** Acepta y cobra. Si la reserva venció, el pedido ya quedó Cancelado y se responde 409 (FR-011a). */
    @PostMapping("/{id}/accept")
    public RestaurantOrderResponse accept(@AuthenticationPrincipal AccountPrincipal principal,
            @PathVariable UUID id) {
        OrderStatusService.Result result = service.accept(principal.id(), id);
        if (result.reservationExpired()) {
            throw new OrderConflictException(OrderConflictException.RESERVATION_EXPIRED,
                    "La reserva del pago venció: el pedido se canceló sin cobro");
        }
        return decided(result);
    }

    @PostMapping("/{id}/reject")
    public RestaurantOrderResponse reject(@AuthenticationPrincipal AccountPrincipal principal,
            @PathVariable UUID id, @Valid @RequestBody(required = false) DecisionRequest request) {
        return decided(service.reject(principal.id(), id, reason(request)));
    }

    @PostMapping("/{id}/start-preparation")
    public RestaurantOrderResponse startPreparation(@AuthenticationPrincipal AccountPrincipal principal,
            @PathVariable UUID id) {
        return response(service.startPreparation(principal.id(), id));
    }

    @PostMapping("/{id}/mark-ready")
    public RestaurantOrderResponse markReady(@AuthenticationPrincipal AccountPrincipal principal,
            @PathVariable UUID id) {
        return response(service.markReady(principal.id(), id));
    }

    private static OrderStatus parse(String value) {
        try {
            OrderStatus status = OrderStatus.valueOf(value);
            if (LISTABLE.contains(status)) {
                return status;
            }
        } catch (IllegalArgumentException e) {
            // se informa abajo como un único error de validación
        }
        throw new RegistrationValidationException("status",
                "El estado debe ser PENDING, ACCEPTED, PREPARING o READY");
    }

    private static String reason(DecisionRequest request) {
        return request == null ? null : request.reason();
    }

    /**
     * Si la decisión llegó con el plazo vencido, el pedido ya quedó Cancelado y liberado (transacción confirmada)
     * y se responde 409 {@code ORDER_EXPIRED} (spec 012, FR-014).
     */
    private RestaurantOrderResponse decided(OrderStatusService.Result result) {
        if (result.expired()) {
            throw new OrderConflictException(OrderConflictException.ORDER_EXPIRED,
                    OrderConflictException.EXPIRED_MESSAGE);
        }
        return response(result);
    }

    private RestaurantOrderResponse response(OrderStatusService.Result result) {
        return response(result, images(List.of(result.order())));
    }

    private RestaurantOrderResponse response(OrderStatusService.Result result, Map<UUID, String> images) {
        return RestaurantOrderResponse.of(result.order(), result.payment(), Instant.now(clock), images);
    }

    /** Foto actual de cada plato de los pedidos, en una sola consulta; los platos sin imagen no aparecen. */
    private Map<UUID, String> images(List<Order> list) {
        Set<UUID> ids = new java.util.HashSet<>();
        list.forEach(order -> order.getLines().forEach(line -> ids.add(line.getProductId())));
        Map<UUID, String> images = new HashMap<>();
        if (!ids.isEmpty()) {
            for (Product product : products.findAllById(ids)) {
                if (product.getImageUrl() != null) {
                    images.put(product.getId(), product.getImageUrl());
                }
            }
        }
        return images;
    }
}
