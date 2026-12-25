using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

namespace AutoTrack.Models;

public class QuotationViewModel
{
    public int Id { get; set; }
    public string CustomerId { get; set; } = "";
    public int VehicleId { get; set; }
    public byte[] RowVersion { get; set; } = [];
    public string QuoteNo { get; set; } = "";

    [Required(ErrorMessage = "Enter the vehicle registration number.")]
    [StringLength(15)]
    [Display(Name = "Vehicle Reg No.")]
    public string VehicleNo { get; set; } = "";

    [Required(ErrorMessage = "Enter the vehicle make and model.")]
    [StringLength(80)]
    [Display(Name = "Make & Model")]
    public string VehicleModel { get; set; } = "";

    [Display(Name = "Current Mileage (km)")]
    public int? Mileage { get; set; }

    [Required(ErrorMessage = "Enter the customer name.")]
    [StringLength(80)]
    [Display(Name = "Customer Name")]
    public string CustomerName { get; set; } = "";

    [Required(ErrorMessage = "Enter customer phone number.")]
    [Phone]
    [Display(Name = "Phone Number")]
    public string CustomerPhone { get; set; } = "";

    [EmailAddress]
    [Display(Name = "Email Address")]
    public string? CustomerEmail { get; set; }

    [Required(ErrorMessage = "Enter customer complaint / requested work.")]
    [StringLength(500)]
    [Display(Name = "Work Scope / Request")]
    public string CustomerRequest { get; set; } = "";

    public string Status { get; set; } = "Draft";

    [DataType(DataType.Date)]
    [DisplayFormat(DataFormatString = "{0:yyyy-MM-dd}", ApplyFormatInEditMode = true)]
    [Display(Name = "Date Created")]
    [JsonPropertyName("createdAt")]
    public DateTime DateCreated { get; set; } = DateTime.Today;

    [DataType(DataType.Date)]
    [DisplayFormat(DataFormatString = "{0:yyyy-MM-dd}", ApplyFormatInEditMode = true)]
    [Display(Name = "Valid Until (Expiry)")]
    public DateTime ExpiryDate { get; set; } = DateTime.Today.AddDays(14);

    [StringLength(500)]
    public string? Notes { get; set; }

    // Owner Approval properties
    [JsonIgnore]
    public string? OwnerRemarks { get; set; }
    [JsonIgnore]
    public DateTime? OwnerApprovedDate { get; set; }
    [JsonIgnore]
    public string? ApprovedBy { get; set; }

    // Job Card reference once converted
    public int? ConvertedJobCardId { get; set; }
    public string? ConvertedJobCardNo { get; set; }

    // Line items
    [JsonIgnore]
    public List<QuotationPartItem> Parts { get; set; } = new();
    [JsonIgnore]
    public List<QuotationLabourItem> Labour { get; set; } = new();

    // Financial calculations
    [Display(Name = "Discount (%)")]
    [Range(0, 100)]
    public decimal DiscountPercent { get; set; } = 0;

    [Display(Name = "Include VAT (18%)")]
    public bool IncludeVat { get; set; } = false;
    public decimal PartsSubtotal { get; private set; }
    public decimal LabourSubtotal { get; private set; }
    public decimal NetSubtotal { get; private set; }
    public decimal DiscountAmount { get; private set; }
    public decimal VatAmount { get; private set; }
    public decimal GrandTotal { get; private set; }

    [JsonIgnore]
    public List<QuotationAuditItem> AuditLogs { get; set; } = new();

    // SQL Server supplies the API totals. Only the mock store calculates them locally.
    internal void CalculateMockTotals()
    {
        PartsSubtotal = Parts.Sum(p => p.LineTotal);
        LabourSubtotal = Labour.Sum(l => l.LineTotal);
        NetSubtotal = PartsSubtotal + LabourSubtotal;
        DiscountAmount = Math.Round(NetSubtotal * (DiscountPercent / 100m), 2);
        var afterDiscount = NetSubtotal - DiscountAmount;
        VatAmount = IncludeVat ? Math.Round(afterDiscount * 0.18m, 2) : 0m;
        GrandTotal = afterDiscount + VatAmount;
    }
}
