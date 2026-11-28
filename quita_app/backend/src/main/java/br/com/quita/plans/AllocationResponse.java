package br.com.quita.plans;

import java.util.List;

public record AllocationResponse(List<Row> rows, long leftCents, long totalNeedCents, long shortfallCents) {
    public record Row(long id, String name, boolean essential, long needCents, long giveCents, String status) { }
}
