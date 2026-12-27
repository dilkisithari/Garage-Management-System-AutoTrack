namespace AutoTrack.Models.Quotation;

public sealed record QuotationAuditEntry(DateTime OccurredAt, string ActorUsername, string Action,
    string? OldStatus, string NewStatus, decimal? OldGrandTotal, decimal NewGrandTotal,
    DateTime? OldDiscountApprovedAt, DateTime? NewDiscountApprovedAt, int? OldJobCardId, int? NewJobCardId);
