using AutoTrack.Auth;
using AutoTrack.Filters;
using AutoTrack.Models.JobCards;
using AutoTrack.Services;
using Microsoft.AspNetCore.Mvc;

namespace AutoTrack.Controllers.Api;

/// <summary>
/// Job card API (Option 1). Uses the Identity cookie. For POST/PUT/PATCH/DELETE first call
/// GET /api/antiforgery-token and send the token in the X-CSRF-TOKEN header.
/// Owner and Front Desk see everything; a Mechanic sees only the jobs assigned to them.
/// </summary>
[ApiController]
[AutoValidateAntiforgeryToken]
[JobCardExceptionFilter]
[Route("api/job-cards")]
[AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk, AppRoles.Mechanic)]
public class JobCardsApiController(IJobCardService service) : ControllerBase
{
    // ---------------------------------------------------------------- lists

    /// <summary>Search with paging: ?vehicleNo=&amp;mechanicId=&amp;status=&amp;from=&amp;to=&amp;page=&amp;pageSize=</summary>
    [HttpGet]
    public async Task<ActionResult<PagedResult<JobCardSummary>>> Search([FromQuery] JobCardSearchCriteria criteria) =>
        Ok(await service.SearchAsync(criteria, User));

    /// <summary>The job board: newest job cards with their tasks, parts and labour.</summary>
    [HttpGet("board")]
    public async Task<ActionResult<List<JobCardDetail>>> Board() =>
        Ok(await service.GetBoardAsync(User));

    /// <summary>Active mechanics, for the "assign mechanic" drop-down.</summary>
    [HttpGet("mechanics")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<IReadOnlyList<MechanicOption>>> Mechanics() =>
        Ok(await service.GetMechanicsAsync());

    /// <summary>Is this part in stock? ?partName=Spark plug&amp;quantity=4</summary>
    [HttpGet("parts/availability")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<PartAvailability>> CheckPart(
        [FromQuery] string partName, [FromQuery] int quantity = 1) =>
        Ok(await service.CheckPartAsync(partName, quantity, User));

    // ---------------------------------------------------------------- one job card

    [HttpGet("{id:int}")]
    public async Task<ActionResult<JobCardDetail>> Get(int id)
    {
        var job = await service.GetAsync(id, User);
        return job is null ? NotFound() : Ok(job);
    }

    [HttpPost]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> Create([FromBody] JobCardSaveRequest request)
    {
        var job = await service.CreateAsync(request, User);
        return CreatedAtAction(nameof(Get), new { id = job.Id }, job);
    }

    /// <summary>Replaces the job card and its lines. Send the RowVersion from the GET response.</summary>
    [HttpPut("{id:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> Update(int id, [FromBody] JobCardSaveRequest request) =>
        Ok(await service.UpdateAsync(id, request, User));

    [HttpPut("{id:int}/mechanic")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> AssignMechanic(int id, [FromBody] AssignMechanicRequest request) =>
        Ok(await service.AssignMechanicAsync(id, request.MechanicId, User));

    /// <summary>
    /// Change the status. "Completed" runs the CompleteJobCard transaction (owner/front desk only).
    /// A mechanic may only set "In Progress" or "Waiting for Parts" on their own jobs.
    /// </summary>
    [HttpPut("{id:int}/status")]
    public async Task<ActionResult<JobCardDetail>> ChangeStatus(int id, [FromBody] ChangeStatusRequest request) =>
        Ok(await service.ChangeStatusAsync(id, request.Status, User));

    /// <summary>Complete the job: check stock, deduct stock, set Completed and create the invoice, all or nothing.</summary>
    [HttpPost("{id:int}/complete")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<CompletionResult>> Complete(int id) =>
        Ok(await service.CompleteAsync(id, User));

    [HttpGet("{id:int}/history")]
    public async Task<ActionResult<IReadOnlyList<JobStatusHistoryEntry>>> History(int id) =>
        Ok(await service.GetHistoryAsync(id, User));

    // ---------------------------------------------------------------- lines

    [HttpPost("{id:int}/tasks")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> AddTask(int id, [FromBody] JobTaskLine task) =>
        Ok(await service.AddTaskAsync(id, task.Description, User));

    [HttpDelete("{id:int}/tasks/{taskId:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> RemoveTask(int id, int taskId) =>
        Ok(await service.RemoveTaskAsync(id, taskId, User));

    /// <summary>Tick or untick a task (the assigned mechanic may do this).</summary>
    [HttpPut("{id:int}/tasks/{taskId:int}/done")]
    public async Task<ActionResult<JobCardDetail>> SetTaskDone(int id, int taskId, [FromBody] TaskDoneRequest request) =>
        Ok(await service.SetTaskDoneAsync(id, taskId, request.IsDone, User));

    [HttpPost("{id:int}/parts")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> AddPart(int id, [FromBody] JobPartLine part) =>
        Ok(await service.AddPartAsync(id, part, User));

    [HttpDelete("{id:int}/parts/{partId:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> RemovePart(int id, int partId) =>
        Ok(await service.RemovePartAsync(id, partId, User));

    [HttpPost("{id:int}/labour")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> AddLabour(int id, [FromBody] JobLabourLine labour) =>
        Ok(await service.AddLabourAsync(id, labour, User));

    [HttpDelete("{id:int}/labour/{labourId:int}")]
    [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
    public async Task<ActionResult<JobCardDetail>> RemoveLabour(int id, int labourId) =>
        Ok(await service.RemoveLabourAsync(id, labourId, User));

    // ---------------------------------------------------------------- time tracking

    [HttpGet("{id:int}/time")]
    public async Task<ActionResult<JobTimeSummary>> GetTime(int id) =>
        Ok(await service.GetTimeAsync(id, User));

    /// <summary>Start the timer (assigned mechanic only; one running timer per mechanic).</summary>
    [HttpPost("{id:int}/time/start")]
    [AuthorizeRoles(AppRoles.Mechanic)]
    public async Task<ActionResult<JobTimeSummary>> StartTimer(int id) =>
        Ok(await service.StartTimerAsync(id, User));

    [HttpPost("{id:int}/time/stop")]
    [AuthorizeRoles(AppRoles.Mechanic)]
    public async Task<ActionResult<JobTimeSummary>> StopTimer(int id) =>
        Ok(await service.StopTimerAsync(id, User));
}
