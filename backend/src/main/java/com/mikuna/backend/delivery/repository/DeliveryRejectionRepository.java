package com.mikuna.backend.delivery.repository;

import com.mikuna.backend.delivery.model.DeliveryRejection;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface DeliveryRejectionRepository extends JpaRepository<DeliveryRejection, UUID> {

    /** Entregas que ese repartidor ya rechazó: no se le vuelven a ofrecer. */
    @org.springframework.data.jpa.repository.Query("select r.deliveryId from DeliveryRejection r where r.courierId = :courierId")
    java.util.List<UUID> findDeliveryIdsByCourier(@org.springframework.data.repository.query.Param("courierId") UUID courierId);
}
