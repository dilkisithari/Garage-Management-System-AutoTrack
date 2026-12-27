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

    [Display(Name = "Make & Model")]
    public string? VehicleModel { get; set; } = "";

    [Display(Name = "Current Mileage (km)")]
    public int? Mileage { get; set; }

    [Required(ErrorMessage = "Enter the customer name.")]
    [StringLength(80)]
    [Display(Name = "Customer Name")]
    public string CustomerName { get; set; } = "";

    [Phone]
    [Display(Name = "Phone Number")]
    public string? CustomerPhone { get; set; } = "";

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
    public DateTime ExpiryDate { get; set; }
    public DateTime ExpiresAt { get; set; }

    [StringLength(500)]
    public string? Notes { get; set; }

    // Job Card reference once converted
    public int? ConvertedJobCardId { get; set; }
    public string? ConvertedJobCardNo { get; set; }

    public decimal DiscountPercent { get; set; }
    public DateTime? DiscountApprovedAt { get; set; }
    public bool NeedsDiscountApproval => DiscountPercent > 10 && DiscountApprovedAt == null;
    public bool IncludeVat { get; set; }
    public decimal PartsSubtotal { get; private set; }
    public decimal LabourSubtotal { get; private set; }
    public decimal NetSubtotal { get; private set; }
    public decimal DiscountAmount { get; private set; }
    public decimal VatAmount { get; private set; }
    public decimal GrandTotal { get; private set; }
}
