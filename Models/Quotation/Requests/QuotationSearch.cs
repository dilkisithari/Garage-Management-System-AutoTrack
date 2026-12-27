using System.ComponentModel.DataAnnotations;

namespace AutoTrack.Models.Quotation;

public sealed class QuotationSearch
{
    [RegularExpression("Draft|Sent|Accepted|Rejected|Expired")]
    public string? Status { get; init; }
    [StringLength(120)]
    public string? Search { get; init; }
}
