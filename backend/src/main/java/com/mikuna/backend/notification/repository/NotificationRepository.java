package com.mikuna.backend.notification.repository;

import com.mikuna.backend.notification.model.Notification;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface NotificationRepository extends JpaRepository<Notification, UUID> {

    /** El aviso {@code n} es el último que su destinatario tiene de ese pedido. */
    String LATEST_OF_ORDER = "n.recipientId = :recipientId and not exists (select m.id from Notification m "
            + "where m.recipientId = n.recipientId and m.orderId = n.orderId "
            + "and (m.createdAt > n.createdAt or (m.createdAt = n.createdAt and m.seq > n.seq)))";

    /** Último aviso de cada pedido, del más reciente al más antiguo. */
    @Query("select n from Notification n where " + LATEST_OF_ORDER + " order by n.createdAt desc, n.seq desc")
    Page<Notification> findLatestPerOrder(@Param("recipientId") UUID recipientId, Pageable pageable);

    /** Igual que {@link #findLatestPerOrder}, solo los pedidos con novedades sin leer. */
    @Query("select n from Notification n where " + LATEST_OF_ORDER
            + " and n.readAt is null order by n.createdAt desc, n.seq desc")
    Page<Notification> findUnreadPerOrder(@Param("recipientId") UUID recipientId, Pageable pageable);

    /** Pedidos con novedades sin leer. */
    @Query("select count(n) from Notification n where " + LATEST_OF_ORDER + " and n.readAt is null")
    long countUnreadOrders(@Param("recipientId") UUID recipientId);

    Optional<Notification> findByIdAndRecipientId(UUID id, UUID recipientId);

    boolean existsBySourceKeyAndRecipientId(String sourceKey, UUID recipientId);

    /** Marca leídos los avisos propios de un pedido; devuelve las filas afectadas (0 si ya estaban leídos). */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Notification n set n.readAt = :now where n.orderId = :orderId and n.recipientId = :recipientId "
            + "and n.readAt is null")
    int markOrderRead(@Param("orderId") UUID orderId, @Param("recipientId") UUID recipientId,
            @Param("now") Instant now);

    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Notification n set n.readAt = :now where n.recipientId = :recipientId and n.readAt is null")
    int markAllRead(@Param("recipientId") UUID recipientId, @Param("now") Instant now);
}
