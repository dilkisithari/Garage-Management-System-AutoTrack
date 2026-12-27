namespace AutoTrack.Models.Quotation;

public sealed record QuotationMonthlyReport(
    string Month,
    long QuotationCount,
    long AcceptedCount,
    long RejectedCount,
    decimal TotalQuotedValue,
    decimal? AcceptanceRatePercent);
