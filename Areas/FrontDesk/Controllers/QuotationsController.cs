using System.ComponentModel.DataAnnotations;
using AutoTrack.Auth;
using AutoTrack.Data;
using AutoTrack.Models.Quotation;
using AutoTrack.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace AutoTrack.Areas.FrontDesk.Controllers;

[Area("FrontDesk")]
[AutoValidateAntiforgeryToken]
public class QuotationsController(AutoTrackDbContext db) : Controller
{
    private readonly QuotationService service = new(db);

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public Task<IActionResult> Index(QuotationSearch filter) => ListAsync(filter);

    [HttpGet("/Quotation")]
    [AuthorizeRoles(AppRoles.Customer)]
    public Task<IActionResult> CustomerIndex(QuotationSearch filter) => ListAsync(filter);

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public Task<IActionResult> Details(int id) => DetailsAsync(id);

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<IActionResult> Compare(int id, int? from, int? to)
    {
        if (!ModelState.IsValid) return BadRequest();
        var comparison = await service.CompareAsync(id, from, to);
        return comparison == null ? NotFound() : View(comparison);
    }

    [HttpGet("/Quotation/Respond/{id:int}")]
    [AuthorizeRoles(AppRoles.Customer)]
    public Task<IActionResult> Respond(int id) => DetailsAsync(id);

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public Task<IActionResult> Create() => FormAsync(new QuotationSaveRequest());

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<IActionResult> Edit(int id)
    {
        var quote = await service.GetAsync(id, User);
        if (quote == null) return NotFound();
        if (quote.Status != "Draft") return RedirectToAction(nameof(Details), new { id });

        var request = new QuotationSaveRequest
        {
            CustomerId = quote.CustomerId,
            VehicleId = quote.VehicleId,
            CustomerRequest = quote.CustomerRequest,
            Mileage = quote.Mileage,
            Notes = quote.Notes,
            DiscountPercent = quote.DiscountPercent,
            IncludeVat = quote.IncludeVat,
            RowVersion = quote.RowVersion,
            Items = quote.Items.Select(line => new QuotationLineInput
            {
                ItemType = line.ItemType,
                Description = line.Description,
                Quantity = line.Quantity,
                UnitPrice = line.UnitPrice
            }).ToList()
        };
        return await FormAsync(request, id, quote.QuoteNo);
    }

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public Task<IActionResult> Create(QuotationSaveRequest request) => SaveAsync(null, request);

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public Task<IActionResult> Edit(int id, QuotationSaveRequest request) => SaveAsync(id, request);

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner)]
    public async Task<IActionResult> ApproveDiscount(int id, QuotationDiscountApprovalRequest request)
    {
        if (!ModelState.IsValid) return BadRequest();
        try
        {
            await service.ApproveDiscountAsync(id, User, request);
            TempData["Success"] = "Discount approved.";
        }
        catch (SqlException error) when (error.Number == 51001) { return NotFound(); }
        catch (SqlException error) when (error.Number == 51006) { return Forbid(); }
        catch (SqlException error) when (error.Number is 51002 or 51003) { TempData["Error"] = error.Message; }

        return RedirectToAction(nameof(Details), new { id });
    }

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<IActionResult> SendToCustomer(int id)
    {
        try
        {
            await service.SendAsync(id);
            TempData["Success"] = "The quotation is now available to the customer.";
        }
        catch (SqlException error) when (error.Number == 51001) { return NotFound(); }
        catch (SqlException error) when (error.Number == 51002) { TempData["Error"] = error.Message; }

        return RedirectToAction(nameof(Details), new { id });
    }

    [HttpPost("/Quotation/Accept/{id:int}")]
    [AuthorizeRoles(AppRoles.Customer)]
    public Task<IActionResult> Accept(int id) => DecideAsync(id, true);

    [HttpPost("/Quotation/Reject/{id:int}")]
    [AuthorizeRoles(AppRoles.Customer)]
    public Task<IActionResult> Reject(int id) => DecideAsync(id, false);

    private async Task<IActionResult> ListAsync(QuotationSearch filter)
    {
        if (!ModelState.IsValid) return BadRequest();
        ViewBag.SelectedStatus = filter.Status ?? "";
        ViewBag.Search = filter.Search ?? "";
        return View("Index", await service.ListAsync(filter, User));
    }

    private async Task<IActionResult> DetailsAsync(int id)
    {
        var quote = await service.GetAsync(id, User);
        return quote == null ? NotFound() : View("Details", quote);
    }

    private async Task<IActionResult> FormAsync(QuotationSaveRequest request, int? id = null, string? quoteNo = null)
    {
        ViewBag.Id = id;
        ViewBag.QuoteNo = quoteNo;
        ViewBag.Customers = await service.CustomersAsync();
        ViewBag.Vehicles = string.IsNullOrWhiteSpace(request.CustomerId)
            ? new List<QuotationVehicle>()
            : await service.VehiclesAsync(request.CustomerId);
        return View("Form", request);
    }

    private async Task<IActionResult> SaveAsync(int? id, QuotationSaveRequest request)
    {
        if (ModelState.IsValid)
        {
            try
            {
                var saved = await service.SaveAsync(id, request);
                TempData["Success"] = "Draft saved.";
                return RedirectToAction(nameof(Details), new { id = saved.Id });
            }
            catch (ValidationException error) { ModelState.AddModelError("", error.Message); }
            catch (SqlException error) when (error.Number == 51001) { return NotFound(); }
            catch (SqlException error) when (error.Number is >= 51002 and <= 51005)
            {
                ModelState.AddModelError("", error.Message);
            }
            catch (SqlException error) when (error.Number is 2601 or 2627 or 8115)
            {
                ModelState.AddModelError("", error.Number == 8115
                    ? "The quotation total exceeds the supported amount."
                    : "Check for duplicate parts or quotation numbers.");
            }
        }

        var quote = id.HasValue ? await service.GetAsync(id.Value, User) : null;
        if (id.HasValue && quote == null) return NotFound();
        return await FormAsync(request, id, quote?.QuoteNo);
    }

    private async Task<IActionResult> DecideAsync(int id, bool accept)
    {
        try
        {
            var decision = await service.RespondAsync(id, User, accept);
            TempData["Success"] = accept
                ? $"Quotation accepted. Job card {decision.JobNo} created."
                : "Quotation rejected.";
        }
        catch (SqlException error) when (error.Number == 51001) { return NotFound(); }
        catch (SqlException error) when (error.Number == 51002) { TempData["Error"] = error.Message; }

        return RedirectToAction(nameof(Respond), new { id });
    }
}
