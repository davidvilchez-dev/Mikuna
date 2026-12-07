package com.mikuna.backend.delivery;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.mikuna.backend.account.model.Account;
import com.mikuna.backend.support.DeliveryTestSupport;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

/** El repartidor puede recibir entregas solas (AUTO) o elegirlas de la lista de disponibles (MANUAL). */
class ManualClaimIntegrationTest extends DeliveryTestSupport {

    private void mode(String bearer, String mode) throws Exception {
        mvc.perform(put(COURIER + "/assignment-mode").header("Authorization", "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content("{\"mode\":\"" + mode + "\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.mode").value(mode));
    }

    @Test
    void porDefectoEsAutomaticoYSoloAceptaAutoOManual() throws Exception {
        courierAccount("a@mail.com");
        String a = loginAndGetToken("a@mail.com");

        getAs(a, COURIER + "/availability").andExpect(jsonPath("$.mode").value("AUTO"));
        mvc.perform(put(COURIER + "/assignment-mode").header("Authorization", "Bearer " + a)
                .contentType(MediaType.APPLICATION_JSON).content("{\"mode\":\"OTRO\"}")).andExpect(status().isBadRequest());
        mode(a, "MANUAL");
        getAs(a, COURIER + "/availability").andExpect(jsonPath("$.mode").value("MANUAL"));
    }

    @Test
    void quienEligeNoRecibeAsignacionesSolasPeroPuedeTomarLaEntregaDisponible() throws Exception {
        Account a = courierAccount("a@mail.com");
        String tokenA = loginAndGetToken("a@mail.com");
        mode(tokenA, "MANUAL");
        setAvailable(tokenA, true);

        UUID order = readyOrder("man-1");

        assertThat(orderStatus(order)).isEqualTo("READY");
        jdbc.update("update pedidos set delivery_latitude = -13.15, delivery_longitude = -74.22 where id = ?", order);
        jdbc.update("update restaurantes set latitude = -13.16, longitude = -74.21");
        getAs(tokenA, COURIER + "/deliveries/available").andExpect(status().isOk())
                .andExpect(jsonPath("$[0].restaurantLatitude").value(-13.16))
                .andExpect(jsonPath("$[0].restaurantLongitude").value(-74.21))
                .andExpect(jsonPath("$[0].deliveryLatitude").value(-13.15))
                .andExpect(jsonPath("$[0].deliveryLongitude").value(-74.22))
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].orderId").value(order.toString()))
                .andExpect(jsonPath("$[0].deliveryFee").value(5.0));

        courierAct(tokenA, order, "claim").andExpect(status().isOk()).andExpect(jsonPath("$.status").value("ASSIGNED"));
        assertThat(courierOf(order)).isEqualTo(a.getId());
        getAs(tokenA, COURIER + "/deliveries/available").andExpect(jsonPath("$.length()").value(0));
        courierAct(tokenA, order, "claim").andExpect(status().isConflict());
    }

    @Test
    void elAutomaticoSigueRecibiendoYElQueEligeNoPuedeTomarSiEstaDesconectado() throws Exception {
        courierAccount("a@mail.com");
        Account b = courierAccount("b@mail.com");
        String tokenA = loginAndGetToken("a@mail.com");
        String tokenB = loginAndGetToken("b@mail.com");
        mode(tokenA, "MANUAL");
        setAvailable(tokenA, true);
        setAvailable(tokenB, true);

        UUID order = readyOrder("man-2");

        assertThat(courierOf(order)).isEqualTo(b.getId());
        String c = tokenA;
        setAvailable(c, false);
        UUID second = readyOrder("man-3");
        courierAct(c, second, "claim").andExpect(status().isConflict());
        assertThat(orderStatus(second)).isEqualTo("READY");
    }
}
