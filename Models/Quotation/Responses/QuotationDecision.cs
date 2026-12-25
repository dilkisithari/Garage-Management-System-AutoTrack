namespace AutoTrack.Models.Quotation;

public sealed record QuotationDecision(int Id, string Status, int? JobCardId, string? JobNo);
