using System.Security.Claims;
using AutoTrack.Auth;
using AutoTrack.Data;
using AutoTrack.Models;
using AutoTrack.Models.JobCards;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace AutoTrack.Services;

public interface IJobCardService
{
    Task<IReadOnlyList<MechanicOption>> GetMechanicsAsync();
    Task<string?> ResolveMechanicIdAsync(string? mechanicName);

    Task<List<JobCardDetail>> GetBoardAsync(ClaimsPrincipal user);
    Task<PagedResult<JobCardSummary>> SearchAsync(JobCardSearchCriteria criteria, ClaimsPrincipal user);
    Task<JobCardDetail?> GetAsync(int id, ClaimsPrincipal user);

    Task<JobCardDetail> CreateAsync(JobCardSaveRequest request, ClaimsPrincipal user);
    Task<JobCardDetail> UpdateAsync(int id, JobCardSaveRequest request, ClaimsPrincipal user);
    Task<JobCardDetail> AssignMechanicAsync(int id, string mechanicId, ClaimsPrincipal user);
    Task<JobCardDetail> ChangeStatusAsync(int id, string status, ClaimsPrincipal user);
    Task<CompletionResult> CompleteAsync(int id, ClaimsPrincipal user);

    Task<JobCardDetail> AddTaskAsync(int id, string description, ClaimsPrincipal user);
    Task<JobCardDetail> RemoveTaskAsync(int id, int taskId, ClaimsPrincipal user);
    Task<JobCardDetail> SetTaskDoneAsync(int id, int taskId, bool isDone, ClaimsPrincipal user);
    Task<JobCardDetail> AddPartAsync(int id, JobPartLine part, ClaimsPrincipal user);
    Task<JobCardDetail> RemovePartAsync(int id, int partId, ClaimsPrincipal user);
    Task<JobCardDetail> AddLabourAsync(int id, JobLabourLine labour, ClaimsPrincipal user);
    Task<JobCardDetail> RemoveLabourAsync(int id, int labourId, ClaimsPrincipal user);

    Task<PartAvailability> CheckPartAsync(string partName, int quantity, ClaimsPrincipal user);
    Task<IReadOnlyList<JobStatusHistoryEntry>> GetHistoryAsync(int id, ClaimsPrincipal user);

    Task<JobTimeSummary> StartTimerAsync(int id, ClaimsPrincipal user);
    Task<JobTimeSummary> StopTimerAsync(int id, ClaimsPrincipal user);
    Task<JobTimeSummary> GetTimeAsync(int id, ClaimsPrincipal user);
}

/// <summary>
/// Business rules for job cards: validation, who may see or change what, and
/// calling the repository. Controllers stay thin and only call this service.
/// </summary>
public class JobCardService(
    JobCardRepository repository,
    UserManager<AutoTrackUser> users,
    AutoTrackDbContext db) : IJobCardService
{
    private const int BoardLimit = 200;

    // ------------------------------------------------------------ who is calling

    private static JobCardActor ActorOf(ClaimsPrincipal user) =>
        new(user.Identity?.Name ?? "Anonymous", user.FindFirstValue(ClaimTypes.NameIdentifier));

    private static bool IsStaff(ClaimsPrincipal user) =>
        user.IsInRole(AppRoles.Owner) || user.IsInRole(AppRoles.FrontDesk);

    private static bool IsMechanicOnly(ClaimsPrincipal user) =>
        !IsStaff(user) && user.IsInRole(AppRoles.Mechanic);

    /// <summary>Staff see every job; a mechanic sees only the jobs assigned to them; nobody else sees job cards here.</summary>
    private static void EnsureCanSee(JobCardDetail job, ClaimsPrincipal user)
    {
        if (IsStaff(user))
            return;
        if (IsMechanicOnly(user) && job.MechanicId == user.FindFirstValue(ClaimTypes.NameIdentifier))
            return;
        throw new JobCardException(JobCardError.NotFound, "Job card not found.");
    }

    private static void EnsureStaff(ClaimsPrincipal user, string message)
    {
        if (!IsStaff(user))
            throw new JobCardException(JobCardError.Forbidden, message);
    }

    private async Task<JobCardDetail> LoadVisibleAsync(int id, ClaimsPrincipal user)
    {
        var job = await repository.GetAsync(id, ActorOf(user))
                  ?? throw new JobCardException(JobCardError.NotFound, "Job card not found.");
        EnsureCanSee(job, user);
        return job;
    }

    // ------------------------------------------------------------ mechanics

    public async Task<IReadOnlyList<MechanicOption>> GetMechanicsAsync()
    {
        var mechanics = await users.GetUsersInRoleAsync(AppRoles.Mechanic);
        return mechanics
            .Where(mechanic => mechanic.IsActive)
            .OrderBy(mechanic => mechanic.FullName)
            .Select(mechanic => new MechanicOption { Id = mechanic.Id, FullName = mechanic.FullName })
            .ToList();
    }

    /// <summary>The job card form picks a mechanic by name; this finds the user id.</summary>
    public async Task<string?> ResolveMechanicIdAsync(string? mechanicName)
    {
        if (string.IsNullOrWhiteSpace(mechanicName))
            return null;

        var mechanics = await GetMechanicsAsync();
        var match = mechanics.FirstOrDefault(
            mechanic => string.Equals(mechanic.FullName, mechanicName.Trim(), StringComparison.OrdinalIgnoreCase));
        return match?.Id
               ?? throw new JobCardException(JobCardError.Invalid, $"Mechanic '{mechanicName}' was not found.");
    }

    private async Task EnsureMechanicAsync(string? mechanicId)
    {
        if (mechanicId is null)
            return;

        var mechanic = await users.FindByIdAsync(mechanicId);
        if (mechanic is null || !mechanic.IsActive || !await users.IsInRoleAsync(mechanic, AppRoles.Mechanic))
            throw new JobCardException(JobCardError.Invalid, "The selected user is not an active mechanic.");
    }

    // ------------------------------------------------------------ reading

    public async Task<List<JobCardDetail>> GetBoardAsync(ClaimsPrincipal user)
    {
        if (!IsStaff(user) && !IsMechanicOnly(user))
            throw new JobCardException(JobCardError.Forbidden, "You cannot view job cards.");

        var restrictTo = IsMechanicOnly(user) ? user.FindFirstValue(ClaimTypes.NameIdentifier) : null;
        return await repository.ListDetailedAsync(BoardLimit, restrictTo, ActorOf(user));
    }

    public async Task<PagedResult<JobCardSummary>> SearchAsync(JobCardSearchCriteria criteria, ClaimsPrincipal user)
    {
        if (!IsStaff(user) && !IsMechanicOnly(user))
            throw new JobCardException(JobCardError.Forbidden, "You cannot view job cards.");
        if (!string.IsNullOrWhiteSpace(criteria.Status) && !JobCardStatus.IsValid(criteria.Status.Trim()))
            throw new JobCardException(JobCardError.Invalid,
                $"Status must be one of: {string.Join(", ", JobCardStatus.All)}.");

        var restrictTo = IsMechanicOnly(user) ? user.FindFirstValue(ClaimTypes.NameIdentifier) : null;
        return await repository.SearchAsync(criteria, restrictTo, ActorOf(user));
    }

    public async Task<JobCardDetail?> GetAsync(int id, ClaimsPrincipal user)
    {
        var job = await repository.GetAsync(id, ActorOf(user));
        if (job is null)
            return null;
        EnsureCanSee(job, user);
        return job;
    }

    // ------------------------------------------------------------ create / update

    public async Task<JobCardDetail> CreateAsync(JobCardSaveRequest request, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can create job cards.");
        Normalize(request);
        if (request.Status == JobCardStatus.Completed)
            throw new JobCardException(JobCardError.Invalid,
                "Create the job card first, then complete it once the work and parts are recorded.");
        await EnsureMechanicAsync(request.MechanicId);

        var actor = ActorOf(user);
        var customerId = await ResolveCustomerAsync(request.VehicleNo, request.CustomerName);
        var id = await repository.CreateAsync(request, customerId, actor);
        return (await repository.GetAsync(id, actor))!;
    }

    public async Task<JobCardDetail> UpdateAsync(int id, JobCardSaveRequest request, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can edit job cards.");
        Normalize(request);

        if (string.IsNullOrWhiteSpace(request.RowVersion))
            throw new JobCardException(JobCardError.Invalid,
                "RowVersion is required. Use the value returned when you loaded the job card.");
        byte[] rowVersion;
        try
        {
            rowVersion = Convert.FromBase64String(request.RowVersion);
        }
        catch (FormatException)
        {
            throw new JobCardException(JobCardError.Invalid, "RowVersion is not valid.");
        }

        var actor = ActorOf(user);
        var existing = await repository.GetAsync(id, actor)
                       ?? throw new JobCardException(JobCardError.NotFound, "Job card not found.");
        if (existing.Status == JobCardStatus.Completed)
            throw new JobCardException(JobCardError.Locked,
                "This job card is completed and its invoice has been issued, so it can no longer be changed.");

        await EnsureMechanicAsync(request.MechanicId);

        // "Completed" is only reachable through the CompleteJobCard procedure.
        var wantsComplete = request.Status == JobCardStatus.Completed;
        if (wantsComplete)
            request.Status = existing.Status;

        var customerId = await ResolveCustomerAsync(request.VehicleNo, request.CustomerName);
        await repository.UpdateAsync(id, request, customerId, rowVersion, actor);

        if (wantsComplete)
            await repository.CompleteAsync(id, actor);

        return (await repository.GetAsync(id, actor))!;
    }

    public async Task<JobCardDetail> AssignMechanicAsync(int id, string mechanicId, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can assign a mechanic.");
        if (string.IsNullOrWhiteSpace(mechanicId))
            throw new JobCardException(JobCardError.Invalid, "MechanicId is required.");
        await EnsureMechanicAsync(mechanicId.Trim());

        await repository.AssignMechanicAsync(id, mechanicId.Trim(), ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> ChangeStatusAsync(int id, string status, ClaimsPrincipal user)
    {
        status = (status ?? "").Trim();
        if (!JobCardStatus.IsValid(status))
            throw new JobCardException(JobCardError.Invalid,
                $"Status must be one of: {string.Join(", ", JobCardStatus.All)}.");

        await LoadVisibleAsync(id, user);
        var actor = ActorOf(user);

        if (status == JobCardStatus.Completed)
        {
            EnsureStaff(user, "Only the owner or front desk can complete a job card.");
            await repository.CompleteAsync(id, actor);
        }
        else
        {
            if (IsMechanicOnly(user) && status is not (JobCardStatus.InProgress or JobCardStatus.WaitingForParts))
                throw new JobCardException(JobCardError.Forbidden,
                    "Mechanics can only set 'In Progress' or 'Waiting for Parts'.");
            await repository.SetStatusAsync(id, status, actor);
        }

        return await LoadVisibleAsync(id, user);
    }

    public async Task<CompletionResult> CompleteAsync(int id, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can complete a job card.");
        return await repository.CompleteAsync(id, ActorOf(user));
    }

    // ------------------------------------------------------------ single lines

    public async Task<JobCardDetail> AddTaskAsync(int id, string description, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can add tasks.");
        description = (description ?? "").Trim();
        Require(description.Length is > 0 and <= 200, "Task description is required (max 200 characters).");

        await repository.AddTaskAsync(id, description, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> RemoveTaskAsync(int id, int taskId, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can remove tasks.");
        await repository.RemoveTaskAsync(id, taskId, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> SetTaskDoneAsync(int id, int taskId, bool isDone, ClaimsPrincipal user)
    {
        await LoadVisibleAsync(id, user);
        await repository.SetTaskDoneAsync(id, taskId, isDone, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> AddPartAsync(int id, JobPartLine part, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can add parts.");
        part.PartName = (part.PartName ?? "").Trim();
        Require(part.PartName.Length is > 0 and <= 120, "Part name is required (max 120 characters).");
        Require(part.Quantity >= 1, "Part quantity must be at least 1.");
        Require(part.UnitPrice >= 0, "Unit price cannot be negative.");
        part.UnitPrice = Math.Round(part.UnitPrice, 2);

        await repository.AddPartAsync(id, part, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> RemovePartAsync(int id, int partId, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can remove parts.");
        await repository.RemovePartAsync(id, partId, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> AddLabourAsync(int id, JobLabourLine labour, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can add labour.");
        labour.Description = (labour.Description ?? "").Trim();
        Require(labour.Description.Length is > 0 and <= 200, "Labour description is required (max 200 characters).");
        Require(labour.Hours > 0 && labour.Hours <= 9999, "Labour hours must be greater than 0.");
        Require(labour.Rate >= 0, "Labour rate cannot be negative.");
        labour.Hours = Math.Round(labour.Hours, 2);
        labour.Rate = Math.Round(labour.Rate, 2);

        await repository.AddLabourAsync(id, labour, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    public async Task<JobCardDetail> RemoveLabourAsync(int id, int labourId, ClaimsPrincipal user)
    {
        EnsureStaff(user, "Only the owner or front desk can remove labour.");
        await repository.RemoveLabourAsync(id, labourId, ActorOf(user));
        return await LoadVisibleAsync(id, user);
    }

    // ------------------------------------------------------------ extras

    public async Task<PartAvailability> CheckPartAsync(string partName, int quantity, ClaimsPrincipal user)
    {
        partName = (partName ?? "").Trim();
        Require(partName.Length > 0, "Part name is required.");
        Require(quantity >= 1, "Quantity must be at least 1.");
        return await repository.CheckPartAsync(partName, quantity, ActorOf(user));
    }

    public async Task<IReadOnlyList<JobStatusHistoryEntry>> GetHistoryAsync(int id, ClaimsPrincipal user)
    {
        await LoadVisibleAsync(id, user);
        return await repository.GetHistoryAsync(id, ActorOf(user));
    }

    public async Task<JobTimeSummary> StartTimerAsync(int id, ClaimsPrincipal user)
    {
        var mechanicId = EnsureAssignedMechanic(await LoadVisibleAsync(id, user), user);
        await repository.StartTimerAsync(id, mechanicId, ActorOf(user));
        return await repository.GetTimeAsync(id, ActorOf(user));
    }

    public async Task<JobTimeSummary> StopTimerAsync(int id, ClaimsPrincipal user)
    {
        var mechanicId = EnsureAssignedMechanic(await LoadVisibleAsync(id, user), user);
        await repository.StopTimerAsync(id, mechanicId, ActorOf(user));
        return await repository.GetTimeAsync(id, ActorOf(user));
    }

    public async Task<JobTimeSummary> GetTimeAsync(int id, ClaimsPrincipal user)
    {
        await LoadVisibleAsync(id, user);
        return await repository.GetTimeAsync(id, ActorOf(user));
    }

    private static string EnsureAssignedMechanic(JobCardDetail job, ClaimsPrincipal user)
    {
        var userId = user.FindFirstValue(ClaimTypes.NameIdentifier);
        if (!user.IsInRole(AppRoles.Mechanic) || userId is null || job.MechanicId != userId)
            throw new JobCardException(JobCardError.Forbidden,
                "Only the mechanic assigned to this job card can use its timer.");
        return userId;
    }

    // ------------------------------------------------------------ validation helpers

    private static void Require(bool condition, string message)
    {
        if (!condition)
            throw new JobCardException(JobCardError.Invalid, message);
    }

    /// <summary>Cleans and validates a save request. The server never trusts the browser.</summary>
    private static void Normalize(JobCardSaveRequest request)
    {
        request.VehicleNo = (request.VehicleNo ?? "").Trim().ToUpperInvariant();
        request.CustomerName = (request.CustomerName ?? "").Trim();
        request.Complaint = (request.Complaint ?? "").Trim();
        request.Notes = string.IsNullOrWhiteSpace(request.Notes) ? null : request.Notes.Trim();
        request.Status = string.IsNullOrWhiteSpace(request.Status) ? JobCardStatus.Pending : request.Status.Trim();
        request.MechanicId = string.IsNullOrWhiteSpace(request.MechanicId) ? null : request.MechanicId.Trim();

        Require(request.VehicleNo.Length is > 0 and <= 15, "Vehicle number is required (max 15 characters).");
        Require(request.CustomerName.Length is > 0 and <= 80, "Customer name is required (max 80 characters).");
        Require(request.Complaint.Length is > 0 and <= 500, "Complaint is required (max 500 characters).");
        Require(request.Notes is null || request.Notes.Length <= 500, "Notes can be at most 500 characters.");
        Require(JobCardStatus.IsValid(request.Status),
            $"Status must be one of: {string.Join(", ", JobCardStatus.All)}.");

        request.Tasks = (request.Tasks ?? new())
            .Where(task => !string.IsNullOrWhiteSpace(task.Description))
            .Select(task => new JobTaskLine { Description = task.Description.Trim(), IsDone = task.IsDone })
            .ToList();
        foreach (var task in request.Tasks)
            Require(task.Description.Length <= 200, "A task description can be at most 200 characters.");

        var parts = (request.Parts ?? new()).Where(part => !string.IsNullOrWhiteSpace(part.PartName)).ToList();
        foreach (var part in parts)
        {
            Require(part.PartName.Trim().Length <= 120, "A part name can be at most 120 characters.");
            Require(part.Quantity >= 1, $"Quantity for '{part.PartName.Trim()}' must be at least 1.");
            Require(part.UnitPrice >= 0, $"Unit price for '{part.PartName.Trim()}' cannot be negative.");
        }

        // The same part twice becomes one line (database rule: one line per part per job card).
        request.Parts = parts
            .GroupBy(part => part.PartName.Trim(), StringComparer.OrdinalIgnoreCase)
            .Select(group => new JobPartLine
            {
                PartName = group.Key,
                Quantity = group.Sum(part => part.Quantity),
                UnitPrice = Math.Round(group.First().UnitPrice, 2)
            })
            .ToList();

        request.Labour = (request.Labour ?? new())
            .Where(line => !string.IsNullOrWhiteSpace(line.Description))
            .Select(line => new JobLabourLine
            {
                Description = line.Description.Trim(),
                Hours = Math.Round(line.Hours, 2),
                Rate = Math.Round(line.Rate, 2)
            })
            .ToList();
        foreach (var line in request.Labour)
        {
            Require(line.Description.Length <= 200, "A labour description can be at most 200 characters.");
            Require(line.Hours > 0 && line.Hours <= 9999, $"Hours for '{line.Description}' must be greater than 0.");
            Require(line.Rate >= 0, $"Rate for '{line.Description}' cannot be negative.");
        }
    }

    /// <summary>
    /// Links the job card to the customer: by the vehicle if it is already on file, otherwise
    /// by the customer's name (creating the vehicle record so service history works).
    /// </summary>
    private async Task<string?> ResolveCustomerAsync(string vehicleNo, string customerName)
    {
        var vehicle = await db.CustomerVehicles.AsNoTracking()
            .SingleOrDefaultAsync(item => item.VehicleNo == vehicleNo);
        if (vehicle != null)
            return vehicle.CustomerId;

        var customers = await users.GetUsersInRoleAsync(AppRoles.Customer);
        var customer = customers.FirstOrDefault(item =>
            item.IsActive && string.Equals(item.FullName, customerName, StringComparison.OrdinalIgnoreCase));
        if (customer is null)
            return null;

        db.CustomerVehicles.Add(new CustomerVehicle { VehicleNo = vehicleNo, CustomerId = customer.Id });
        await db.SaveChangesAsync();
        return customer.Id;
    }
}
