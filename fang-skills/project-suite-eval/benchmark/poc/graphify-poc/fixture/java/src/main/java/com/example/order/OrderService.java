package com.example.order;

/** Graphify POC fixture — service used by OrderController. */
public class OrderService {

    private final OrderRepository repository;

    public OrderService(OrderRepository repository) {
        this.repository = repository;
    }

    public Order getOrder(Long id) {
        return repository.findById(id);
    }

    public void submit(Order order) {
        validate(order);
        repository.save(order);
    }

    private void validate(Order order) {
        if (order == null) {
            throw new IllegalArgumentException("order must not be null");
        }
    }
}
