namespace AutoTrack.Models.Quotation;

public sealed record QuotationComparison(
    List<QuotationRevisionSummary> Versions, QuotationRevision Left, QuotationRevision Right);
