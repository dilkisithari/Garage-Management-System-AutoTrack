namespace AutoTrack.Models.Quotation;

public sealed class QuotationRevision
{
    public int QuotationId { get; init; }
    public string QuoteNo { get; init; } = "";
    public int VersionNo { get; init; }
    public DateTime SavedAt { get; init; }
    public string SavedBy { get; init; } = "";
    public string CustomerId { get; init; } = "";
    public string CustomerName { get; init; } = "";
    public string? CustomerPhone { get; init; }
    public string? CustomerEmail { get; init; }
    public int VehicleId { get; init; }
    public string VehicleNo { get; init; } = "";
    public string? VehicleModel { get; init; }
    public string CustomerRequest { get; init; } = "";
    public int? Mileage { get; init; }
    public string? Notes { get; init; }
    public decimal DiscountPercent { get; init; }
    public bool IncludeVat { get; init; }
    public decimal PartsSubtotal { get; init; }
    public decimal LabourSubtotal { get; init; }
    public decimal NetSubtotal { get; init; }
    public decimal DiscountAmount { get; init; }
    public decimal VatAmount { get; init; }
    public decimal GrandTotal { get; init; }
    public List<QuotationLine> Items { get; set; } = [];
}
