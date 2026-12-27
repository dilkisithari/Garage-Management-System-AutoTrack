namespace AutoTrack.Models.Quotation;

public sealed record QuotationPartPrice(int Id, string Code, string Name, decimal UnitPrice, decimal? LabourRate);
