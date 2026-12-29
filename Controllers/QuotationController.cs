using System.ComponentModel.DataAnnotations;
using AutoTrack.Auth;
using AutoTrack.Data;
using AutoTrack.Models;
using AutoTrack.Models.Quotation;
using AutoTrack.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Data.SqlClient;

namespace AutoTrack.Controllers;

[ApiController]
[Route("api/quotations")]
[AutoValidateAntiforgeryToken]
[QuotationExceptionFilter]
public class QuotationController(AutoTrackDbContext db) : ControllerBase
{
    // Use the request-scoped context without changing the shared startup registrations.
    private readonly QuotationService service = new(db);

    [HttpGet]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk, AppRoles.Customer)]
    public async Task<ActionResult<List<QuotationViewModel>>> List([FromQuery] QuotationSearch filter) =>
        Ok(await service.ListAsync(filter, User));

    [HttpGet("{id:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk, AppRoles.Customer)]
    public async Task<ActionResult<QuotationDetail>> Get(int id)
    {
        var quote = await service.GetAsync(id, User);
        return quote == null ? NotFound() : Ok(quote);
    }

    [HttpGet("reports/monthly")]
    [AuthorizeRoles(AppRoles.Owner)]
    [ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
    public async Task<ActionResult<List<QuotationMonthlyReport>>> MonthlyReport(
        [FromQuery, Range(1, 9999)] int? year) =>
        Ok(await service.MonthlyReportAsync(year));

    [HttpGet("{id:int}/revisions")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<List<QuotationRevisionSummary>>> Revisions(int id)
    {
        var versions = await service.RevisionsAsync(id);
        return versions.Count == 0 ? NotFound() : Ok(versions);
    }

    [HttpGet("{id:int}/revisions/{version:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<QuotationRevision>> Revision(int id, int version)
    {
        var revision = await service.RevisionAsync(id, version);
        return revision == null ? NotFound() : Ok(revision);
    }

    [HttpGet("customers")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<List<QuotationCustomer>>> Customers() =>
        Ok(await service.CustomersAsync());

    /// <summary>Current selling prices and optional hourly labour rates in LKR, searchable by part code or name.</summary>
    [HttpGet("prices")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    [ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
    public ActionResult<List<QuotationPartPrice>> Prices([FromQuery, StringLength(120)] string? search) =>
        Ok(service.Prices(search));

    [HttpGet("customers/{customerId}/vehicles")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<List<QuotationVehicle>>> Vehicles(string customerId) =>
        Ok(await service.VehiclesAsync(customerId));

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<QuotationDetail>> Create(QuotationSaveRequest request)
    {
        var quote = await service.SaveAsync(null, request);
        return CreatedAtAction(nameof(Get), new { id = quote.Id }, quote);
    }

    [HttpPut("{id:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<QuotationDetail>> Edit(int id, QuotationSaveRequest request) =>
        Ok(await service.SaveAsync(id, request));

    [HttpPost("{id:int}/approve-discount")]
    [AuthorizeRoles(AppRoles.Owner)]
    public async Task<IActionResult> ApproveDiscount(int id, QuotationDiscountApprovalRequest request)
    {
        await service.ApproveDiscountAsync(id, User, request);
        return NoContent();
    }

    [HttpPost("{id:int}/send")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<IActionResult> Send(int id)
    {
        await service.SendAsync(id);
        return NoContent();
    }

    [HttpPost("{id:int}/accept")]
    [AuthorizeRoles(AppRoles.Customer)]
    public async Task<ActionResult<QuotationDecision>> Accept(int id) =>
        Ok(await service.RespondAsync(id, User, true));

    [HttpPost("{id:int}/reject")]
    [AuthorizeRoles(AppRoles.Customer)]
    public async Task<ActionResult<QuotationDecision>> Reject(int id) =>
        Ok(await service.RespondAsync(id, User, false));
}

internal sealed class QuotationExceptionFilterAttribute : ExceptionFilterAttribute
{
    public override void OnException(ExceptionContext context)
    {
        context.Result = context.Exception switch
        {
            UnauthorizedAccessException or SqlException { Number: 51006 } => new ForbidResult(),
            ValidationException error => Problem(400, error.Message),
            SqlException { Number: 51001 } => new NotFoundResult(),
            SqlException { Number: 51002 or 51003 } error => Problem(409, error.Message),
            SqlException { Number: 51004 or 51005 } error => Problem(400, error.Message),
            SqlException { Number: 2601 or 2627 } => Problem(409, "Check for duplicate parts or quotation numbers."),
            SqlException { Number: 8115 } => Problem(400, "The quotation total exceeds the supported amount."),
            _ => null
        };
        context.ExceptionHandled = context.Result != null;
    }

    private static ObjectResult Problem(int status, string message) =>
        new(new ProblemDetails { Status = status, Title = message }) { StatusCode = status };
}
