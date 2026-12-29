using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using AutoTrack.Auth;
using AutoTrack.Data;
using AutoTrack.Models;
using AutoTrack.Models.Parts;
using AutoTrack.Models.Quotation;

namespace AutoTrack.Services;

public sealed class QuotationService(AutoTrackDbContext db)
{
    private readonly QuotationRepository repository = new(db);

    public Task<List<QuotationViewModel>> ListAsync(QuotationSearch filter, ClaimsPrincipal user) =>
        repository.ListAsync(filter, CustomerScope(user));

    public Task<QuotationDetail?> GetAsync(int id, ClaimsPrincipal user) =>
        repository.GetAsync(id, CustomerScope(user));

    public Task<List<QuotationMonthlyReport>> MonthlyReportAsync(int? year)
    {
        var today = DateTime.UtcNow;
        var firstMonth = year.HasValue
            ? new DateTime(year.Value, 1, 1)
            : new DateTime(today.Year, today.Month, 1).AddMonths(-11);
        return repository.MonthlyReportAsync(firstMonth);
    }

    public Task<List<QuotationRevisionSummary>> RevisionsAsync(int id) => repository.RevisionsAsync(id);

    public Task<QuotationRevision?> RevisionAsync(int id, int version) => repository.RevisionAsync(id, version);

    public async Task<QuotationComparison?> CompareAsync(int id, int? from, int? to)
    {
        var versions = await repository.RevisionsAsync(id);
        if (versions.Count == 0) return null;

        var left = await repository.RevisionAsync(id, from ?? versions[Math.Min(1, versions.Count - 1)].VersionNo);
        var right = await repository.RevisionAsync(id, to ?? versions[0].VersionNo);
        return left == null || right == null ? null : new QuotationComparison(versions, left, right);
    }

    public Task<List<QuotationCustomer>> CustomersAsync() => repository.CustomersAsync();

    public List<QuotationPartPrice> Prices(string? search)
    {
        var term = search?.Trim() ?? "";
        return MockPartData.All()
            .Where(part => part.IsActive && part.MatchesCodeOrName(term))
            .Select(part => new QuotationPartPrice(part.Id, part.Code, part.Name, part.Price, part.LabourRate))
            .ToList();
    }

    public Task<List<QuotationVehicle>> VehiclesAsync(string customerId) =>
        repository.VehiclesAsync(customerId);

    public async Task<QuotationDetail> SaveAsync(int? id, QuotationSaveRequest request)
    {
        if (id.HasValue && request.RowVersion is not { Length: 8 })
            throw new ValidationException("Supply the current rowVersion when editing a draft.");
        if (request.DiscountPercent != decimal.Round(request.DiscountPercent, 2))
            throw new ValidationException("Use up to two decimal places for the discount.");
        if (request.Items.Any(item => item == null))
            throw new ValidationException("Each quotation item must contain a part or labour line.");

        var savedId = await repository.SaveAsync(id, request);
        return await repository.GetAsync(savedId, null)
            ?? throw new InvalidOperationException("The saved quotation could not be loaded.");
    }

    public Task ApproveDiscountAsync(int id, ClaimsPrincipal user, QuotationDiscountApprovalRequest request)
    {
        var ownerId = user.FindFirstValue(ClaimTypes.NameIdentifier);
        if (!user.IsInRole(AppRoles.Owner) || string.IsNullOrWhiteSpace(ownerId))
            throw new UnauthorizedAccessException();

        return repository.ApproveDiscountAsync(id, ownerId, request.RowVersion);
    }

    public Task SendAsync(int id) => repository.SendAsync(id);

    public Task<QuotationDecision> RespondAsync(int id, ClaimsPrincipal user, bool accept) =>
        repository.RespondAsync(id, CustomerId(user), user.Identity?.Name, accept);

    private static string? CustomerScope(ClaimsPrincipal user)
    {
        if (user.IsInRole(AppRoles.Customer)) return CustomerId(user);
        if (user.IsInRole(AppRoles.Owner) || user.IsInRole(AppRoles.FrontDesk)) return null;
        throw new UnauthorizedAccessException();
    }

    private static string CustomerId(ClaimsPrincipal user)
    {
        var id = user.FindFirstValue(ClaimTypes.NameIdentifier);
        if (!user.IsInRole(AppRoles.Customer) || string.IsNullOrWhiteSpace(id))
            throw new UnauthorizedAccessException();
        return id;
    }
}
