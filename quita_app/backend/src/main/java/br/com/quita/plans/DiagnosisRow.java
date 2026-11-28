package br.com.quita.plans;

public record DiagnosisRow(long id, long monthlyInterestCents, boolean rateKnown, boolean minimumCoversInterest) { }
