package com.example.order;

/** Graphify POC fixture — minimal domain object. */
public class Order {

    private final Long id;

    public Order(Long id) {
        this.id = id;
    }

    public Long getId() {
        return id;
    }
}
