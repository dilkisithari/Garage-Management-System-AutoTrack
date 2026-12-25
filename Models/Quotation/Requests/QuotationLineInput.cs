using System.ComponentModel.DataAnnotations;

namespace AutoTrack.Models.Quotation;

public sealed class QuotationLineInput : IValidatableObject
{
    [Required, RegularExpression("Part|Labour")]
    public string ItemType { get; init; } = "";
    [Required, StringLength(200)]
    public string Description { get; init; } = "";
    [Required]
    public decimal? Quantity { get; init; }
    [Required]
    public decimal? UnitPrice { get; init; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (ItemType == "Part" && Description.Trim().Length > 120)
            yield return new ValidationResult("Part names can be at most 120 characters.", [nameof(Description)]);

        if (Quantity is decimal quantity && (quantity <= 0 ||
            (ItemType == "Part" && (quantity > int.MaxValue || quantity != decimal.Truncate(quantity))) ||
            (ItemType == "Labour" && (quantity > 99999.99m || quantity != decimal.Round(quantity, 2)))))
            yield return new ValidationResult("Use a positive whole part quantity or labour hours with up to two decimals.",
                [nameof(Quantity)]);

        if (UnitPrice is decimal price && (price < 0 || price > 9999999999999999.99m || price != decimal.Round(price, 2)))
            yield return new ValidationResult("Enter a non-negative price with up to two decimal places.", [nameof(UnitPrice)]);
    }
}
