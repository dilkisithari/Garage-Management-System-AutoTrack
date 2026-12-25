using System.ComponentModel.DataAnnotations;

namespace AutoTrack.Models.Quotation;

public sealed class QuotationSaveRequest
{
    [Required, StringLength(450)]
    public string CustomerId { get; init; } = "";
    [Range(1, int.MaxValue)]
    public int VehicleId { get; init; }
    [Required, StringLength(500)]
    public string CustomerRequest { get; init; } = "";
    [Range(0, int.MaxValue)]
    public int? Mileage { get; init; }
    [StringLength(500)]
    public string? Notes { get; init; }
    public DateTime ExpiryDate { get; init; } = DateTime.UtcNow.Date.AddDays(14);
    [Range(0, 100)]
    public decimal DiscountPercent { get; init; }
    public bool IncludeVat { get; init; }
    public byte[]? RowVersion { get; init; }
    [Required]
    public List<QuotationLineInput> Items { get; init; } = [];
}
