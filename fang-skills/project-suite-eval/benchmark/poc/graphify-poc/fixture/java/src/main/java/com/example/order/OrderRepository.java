package com.example.order;

/** Graphify POC fixture — repository with a method called by OrderService. */
public class OrderRepository {

    public Order findById(Long id) {
        // fixture: no real persistence
        return id == null ? null : new Order(id);
    }

    public void save(Order order) {
        // fixture: no real persistence
    }
}
