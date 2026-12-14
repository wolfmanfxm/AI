package com.example.order;

/** Graphify POC fixture — controller calling OrderService methods. */
public class OrderController {

    private final OrderService service;

    public OrderController(OrderService service) {
        this.service = service;
    }

    public Order detail(Long id) {
        return service.getOrder(id);
    }

    public void submit(Order order) {
        service.submit(order);
    }
}
