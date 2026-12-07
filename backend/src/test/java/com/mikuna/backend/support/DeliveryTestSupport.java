package com.mikuna.backend.support;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.mikuna.backend.account.model.Account;
import com.mikuna.backend.account.model.Role;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;

/** Escenario de la spec 008: pedidos Listos para recoger, repartidores y administrador con sus tokens. */
public abstract class DeliveryTestSupport extends OrderStatusTestSupport {

    protected static final String COURIER = "/api/courier";
    protected static final String ADMIN_DELIVERIES = "/api/admin/deliveries";

    protected Account courierAccount(String email) {
        return registrationService.registerPublic("Repartidor " + email, email, PASSWORD, PASSWORD, Role.COURIER);
    }

    protected String adminToken() throws Exception {
        admin("admin@mail.com");
        return loginAndGetToken("admin@mail.com");
    }

    protected ResultActions putAvailability(String bearer, boolean available) throws Exception {
        return mvc.perform(put(COURIER + "/availability").header("Authorization", "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content("{\"available\":" + available + "}"));
    }

    protected void setAvailable(String bearer, boolean available) throws Exception {
        putAvailability(bearer, available).andExpect(status().isOk());
    }

    protected ResultActions getAs(String bearer, String path) throws Exception {
        var request = get(path);
        return mvc.perform(bearer == null ? request : request.header("Authorization", "Bearer " + bearer));
    }

    /** Envía una ubicación del repartidor (spec 009). */
    protected ResultActions sendLocation(String bearer, double latitude, double longitude, Instant recordedAt)
            throws Exception {
        return sendLocationJson(bearer, "{\"latitude\":%s,\"longitude\":%s,\"recordedAt\":\"%s\"}"
                .formatted(latitude, longitude, recordedAt));
    }

    protected ResultActions sendLocationJson(String bearer, String json) throws Exception {
        var request = put(COURIER + "/location").contentType(MediaType.APPLICATION_JSON).content(json);
        return mvc.perform(bearer == null ? request : request.header("Authorization", "Bearer " + bearer));
    }

    protected ResultActions tracking(String bearer, UUID orderId) throws Exception {
        return getAs(bearer, ORDERS + "/" + orderId + "/tracking");
    }

    protected ResultActions notifications(String bearer, String query) throws Exception {
        return getAs(bearer, "/api/notifications" + query);
    }

    protected int unreadCount(String bearer) throws Exception {
        String body = getAs(bearer, "/api/notifications/unread-count").andExpect(status().isOk()).andReturn()
                .getResponse().getContentAsString();
        return ((Number) com.jayway.jsonpath.JsonPath.read(body, "$.unread")).intValue();
    }

    /** Avisos de una cuenta como «TIPO» en orden cronológico de la base. */
    protected List<String> noticeTypes(UUID accountId) {
        return jdbc.queryForList("select type from avisos where recipient_id = ? order by created_at, seq",
                String.class, accountId);
    }

    protected String pinOf(UUID orderId) {
        List<String> pins = jdbc.queryForList("select delivery_pin from pedidos where id = ?", String.class, orderId);
        return pins.isEmpty() ? null : pins.get(0);
    }

    /** Para {@code complete} envía el código correcto del pedido, como haría el repartidor. */
    protected ResultActions courierAct(String bearer, UUID orderId, String action) throws Exception {
        String pin = "complete".equals(action) ? pinOf(orderId) : null;
        if (pin != null) {
            return courierAct(bearer, orderId, action, "{\"pin\":\"" + pin + "\"}");
        }
        return act(bearer, COURIER + "/deliveries/" + orderId + "/" + action);
    }

    protected ResultActions courierAct(String bearer, UUID orderId, String action, String json) throws Exception {
        return act(bearer, COURIER + "/deliveries/" + orderId + "/" + action, json);
    }

    protected ResultActions adminAct(String bearer, UUID orderId, String action) throws Exception {
        return act(bearer, ADMIN_DELIVERIES + "/" + orderId + "/" + action);
    }

    protected ResultActions adminAssign(String bearer, UUID orderId, UUID courierId) throws Exception {
        return act(bearer, ADMIN_DELIVERIES + "/" + orderId + "/assign", "{\"courierId\":\"" + courierId + "\"}");
    }

    /** Un pedido llevado por la API hasta Listo para recoger (la asignación automática ya corrió tras el commit). */
    protected UUID readyOrder(String key) throws Exception {
        UUID id = placeOrder(key);
        restaurantAct(id, "accept").andExpect(status().isOk());
        restaurantAct(id, "start-preparation").andExpect(status().isOk());
        restaurantAct(id, "mark-ready").andExpect(status().isOk());
        return id;
    }

    protected UUID courierOf(UUID orderId) {
        List<UUID> ids = jdbc.query("select courier_id from entregas where order_id = ?",
                (rs, n) -> rs.getObject(1, UUID.class), orderId);
        return ids.isEmpty() ? null : ids.get(0);
    }

    protected void freeSince(UUID courierId, Instant when) {
        jdbc.update("update repartidores_disponibilidad set free_since = ? where courier_id = ?",
                Timestamp.from(when), courierId);
    }

    /** Cambios de estado como «DE→A» en orden cronológico. */
    protected List<String> transitions(UUID orderId) {
        return changesOf(orderId).stream().map(c -> c.get("from_status") + "→" + c.get("to_status")).toList();
    }
}
