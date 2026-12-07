package com.mikuna.backend.order.service;

import com.mikuna.backend.catalog.model.Product;
import com.mikuna.backend.catalog.repository.ProductRepository;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Component;

/** Foto actual de cada plato de unos pedidos, en una sola consulta; los platos sin imagen no aparecen. */
@Component
public class OrderLineImages {

    private final ProductRepository products;

    public OrderLineImages(ProductRepository products) {
        this.products = products;
    }

    public Map<UUID, String> of(List<UUID> productIds) {
        Set<UUID> ids = productIds.stream().collect(Collectors.toSet());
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
