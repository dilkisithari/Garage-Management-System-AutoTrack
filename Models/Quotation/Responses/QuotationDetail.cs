namespace AutoTrack.Models.Quotation;

public sealed class QuotationDetail : QuotationViewModel
{
    public List<QuotationLine> Items { get; set; } = [];
    public List<QuotationAuditEntry> Audit { get; set; } = [];
}
