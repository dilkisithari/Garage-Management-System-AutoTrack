namespace AutoTrack.Models.Quotation;

public sealed record QuotationLine(int LineNumber, string ItemType, string Description,
    decimal Quantity, decimal UnitPrice, decimal LineTotal);
