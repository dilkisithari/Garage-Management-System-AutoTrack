using System.ComponentModel.DataAnnotations;

namespace AutoTrack.Models.Quotation;

public sealed class QuotationDiscountApprovalRequest
{
    [Required, MinLength(8), MaxLength(8)]
    public byte[] RowVersion { get; init; } = [];
}
