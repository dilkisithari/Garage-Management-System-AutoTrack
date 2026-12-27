namespace AutoTrack.Models.Quotation;

public sealed record QuotationRevisionSummary(int VersionNo, DateTime SavedAt, string SavedBy, decimal GrandTotal);
