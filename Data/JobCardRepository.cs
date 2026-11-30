using System.Data;
using System.Data.Common;
using AutoTrack.Models.JobCards;
using Dapper;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace AutoTrack.Data;

/// <summary>Who is doing the work. The name goes into SESSION_CONTEXT for the audit and history triggers.</summary>
public record JobCardActor(string UserName, string? UserId);

/// <summary>
/// All SQL for job cards (Dapper + stored procedures). Every write that touches more
/// than one table runs in one transaction. Business rules live in JobCardService.
/// </summary>
public class JobCardRepository(AutoTrackDbContext db)
{
    private readonly DbConnection _connection = db.Database.GetDbConnection();

    private const string JobSelect = @"
SELECT jc.Id, jc.JobNo, jc.VehicleNo, jc.CustomerId,
       COALESCE(jc.CustomerName, cu.FullName, N'') AS CustomerName,
       jc.Complaint, jc.Notes, jc.Status, jc.DateOpened,
       jc.AssignedMechanicId AS MechanicId, mu.FullName AS MechanicName,
       jc.InvoiceId, inv.InvoiceNo, jc.CompletedAt, jc.RowVer AS RowVersionBytes
FROM dbo.JOB_CARD AS jc
LEFT JOIN dbo.USER_ACCOUNT AS cu ON cu.Id = jc.CustomerId
LEFT JOIN dbo.USER_ACCOUNT AS mu ON mu.Id = jc.AssignedMechanicId
LEFT JOIN dbo.INVOICE AS inv ON inv.Id = jc.InvoiceId";

    // ------------------------------------------------------------ connection

    /// <summary>
    /// Opens the shared connection (the same one EF uses for this request) and tells SQL Server
    /// who the user is, so triggers can record the user name.
    /// </summary>
    private async Task<DbConnection> OpenAsync(JobCardActor actor, CancellationToken ct)
    {
        if (_connection.State != ConnectionState.Open)
            await _connection.OpenAsync(ct);

        await _connection.ExecuteAsync(new CommandDefinition(
            "EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @userName; " +
            "EXEC sys.sp_set_session_context @key = N'UserId', @value = @userId;",
            new { userName = actor.UserName, userId = actor.UserId },
            cancellationToken: ct));
        return _connection;
    }

    // ------------------------------------------------------------ reading

    public async Task<JobCardDetail?> GetAsync(int id, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        using var grid = await conn.QueryMultipleAsync(new CommandDefinition(
            JobSelect + " WHERE jc.Id = @id;" + @"
SELECT Id, Description, IsDone, SortOrder FROM dbo.JOB_TASK WHERE JobCardId = @id ORDER BY SortOrder, Id;
SELECT Id, PartName, Quantity, UnitPrice FROM dbo.JOB_PART WHERE JobCardId = @id ORDER BY Id;
SELECT Id, Description, Hours, Rate FROM dbo.JOB_LABOUR WHERE JobCardId = @id ORDER BY Id;",
            new { id }, cancellationToken: ct));

        var job = await grid.ReadSingleOrDefaultAsync<JobCardDetail>();
        if (job is null)
            return null;

        job.Tasks = (await grid.ReadAsync<JobTaskLine>()).ToList();
        job.Parts = (await grid.ReadAsync<JobPartLine>()).ToList();
        job.Labour = (await grid.ReadAsync<JobLabourLine>()).ToList();
        return job;
    }

    /// <summary>The newest job cards with their lines (for the job board). Pass a mechanic id to see only that mechanic's jobs.</summary>
    public async Task<List<JobCardDetail>> ListDetailedAsync(
        int take, string? mechanicId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        var jobs = (await conn.QueryAsync<JobCardDetail>(new CommandDefinition(
            JobSelect.Replace("SELECT jc.Id", "SELECT TOP (@take) jc.Id") +
            " WHERE (@mechanicId IS NULL OR jc.AssignedMechanicId = @mechanicId)" +
            " ORDER BY jc.DateOpened DESC, jc.Id DESC",
            new { take, mechanicId }, cancellationToken: ct))).ToList();

        if (jobs.Count == 0)
            return jobs;

        var ids = jobs.Select(job => job.Id).ToArray();
        var tasks = (await conn.QueryAsync<TaskRow>(new CommandDefinition(
            "SELECT JobCardId, Id, Description, IsDone, SortOrder FROM dbo.JOB_TASK WHERE JobCardId IN @ids ORDER BY SortOrder, Id",
            new { ids }, cancellationToken: ct))).ToLookup(row => row.JobCardId);
        var parts = (await conn.QueryAsync<PartRow>(new CommandDefinition(
            "SELECT JobCardId, Id, PartName, Quantity, UnitPrice FROM dbo.JOB_PART WHERE JobCardId IN @ids ORDER BY Id",
            new { ids }, cancellationToken: ct))).ToLookup(row => row.JobCardId);
        var labour = (await conn.QueryAsync<LabourRow>(new CommandDefinition(
            "SELECT JobCardId, Id, Description, Hours, Rate FROM dbo.JOB_LABOUR WHERE JobCardId IN @ids ORDER BY Id",
            new { ids }, cancellationToken: ct))).ToLookup(row => row.JobCardId);

        foreach (var job in jobs)
        {
            job.Tasks = tasks[job.Id].Cast<JobTaskLine>().ToList();
            job.Parts = parts[job.Id].Cast<JobPartLine>().ToList();
            job.Labour = labour[job.Id].Cast<JobLabourLine>().ToList();
        }

        return jobs;
    }

    /// <summary>Search and paging (vehicle no., mechanic, status, date range).</summary>
    public async Task<PagedResult<JobCardSummary>> SearchAsync(
        JobCardSearchCriteria criteria, string? restrictToMechanicId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        var page = Math.Max(criteria.Page, 1);
        var pageSize = Math.Clamp(criteria.PageSize, 1, 100);

        const string where = @"
WHERE (@VehicleNo IS NULL OR b.VehicleNo LIKE N'%' + @VehicleNo + N'%')
  AND (@MechanicId IS NULL OR b.MechanicId = @MechanicId)
  AND (@Status IS NULL OR b.Status = @Status)
  AND (@From IS NULL OR b.DateOpened >= @From)
  AND (@To IS NULL OR b.DateOpened < DATEADD(DAY, 1, @To))";

        var args = new
        {
            VehicleNo = Clean(criteria.VehicleNo)?.ToUpperInvariant(),
            MechanicId = restrictToMechanicId ?? Clean(criteria.MechanicId),
            Status = Clean(criteria.Status),
            criteria.From,
            criteria.To,
            Skip = (page - 1) * pageSize,
            Take = pageSize
        };

        var total = await conn.QuerySingleAsync<int>(new CommandDefinition(
            "SELECT COUNT(*) FROM dbo.vw_JobBoard AS b " + where, args, cancellationToken: ct));

        var items = (await conn.QueryAsync<JobCardSummary>(new CommandDefinition(
            "SELECT b.Id, b.JobNo, b.VehicleNo, b.CustomerName, b.Complaint, b.Status, b.DateOpened, " +
            "b.MechanicId, b.MechanicName, b.PartsTotal, b.LabourTotal, b.GrandTotal, b.InvoiceId " +
            "FROM dbo.vw_JobBoard AS b " + where +
            " ORDER BY b.DateOpened DESC, b.Id DESC OFFSET @Skip ROWS FETCH NEXT @Take ROWS ONLY",
            args, cancellationToken: ct))).ToList();

        return new PagedResult<JobCardSummary> { Items = items, Total = total, Page = page, PageSize = pageSize };
    }

    public async Task<PartAvailability> CheckPartAsync(
        string partName, int quantity, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        var stock = await conn.QueryFirstOrDefaultAsync<StockRow>(new CommandDefinition(
            "SELECT TOP (1) Quantity, UnitPrice FROM dbo.STOCK WHERE PartName = @partName ORDER BY Id",
            new { partName }, cancellationToken: ct));

        return new PartAvailability
        {
            PartName = partName,
            Requested = quantity,
            Available = stock?.Quantity ?? 0,
            IsAvailable = stock != null && stock.Quantity >= quantity,
            UnitPrice = stock?.UnitPrice
        };
    }

    public async Task<List<JobStatusHistoryEntry>> GetHistoryAsync(
        int jobCardId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        return (await conn.QueryAsync<JobStatusHistoryEntry>(new CommandDefinition(
            "SELECT Id, OldStatus, NewStatus, ChangedBy, ChangedAt FROM dbo.JOB_STATUS_HISTORY " +
            "WHERE JobCardId = @jobCardId ORDER BY ChangedAt, Id",
            new { jobCardId }, cancellationToken: ct))).ToList();
    }

    // ------------------------------------------------------------ create / update

    public async Task<int> CreateAsync(
        JobCardSaveRequest request, string? customerId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        await using var tx = await conn.BeginTransactionAsync(ct);

        var id = await conn.QuerySingleAsync<int>(new CommandDefinition(@"
DECLARE @n int = NEXT VALUE FOR dbo.seq_JobCardNo;
DECLARE @jobNo nvarchar(30) = N'JC-' + CASE WHEN @n < 100000
    THEN RIGHT(N'00000' + CONVERT(nvarchar(10), @n), 5) ELSE CONVERT(nvarchar(10), @n) END;
INSERT dbo.JOB_CARD (JobNo, VehicleNo, CustomerId, CustomerName, DateOpened, Complaint, Notes,
                     AssignedMechanicId, WorkDone, PartsJson, LabourJson, TotalCost, Status)
VALUES (@jobNo, @VehicleNo, @CustomerId, @CustomerName, @DateOpened, @Complaint, @Notes,
        @MechanicId, N'', N'[]', N'[]', 0, @Status);
SELECT CONVERT(int, SCOPE_IDENTITY());",
            new
            {
                request.VehicleNo,
                CustomerId = customerId,
                request.CustomerName,
                DateOpened = request.DateOpened ?? DateTime.Today,
                request.Complaint,
                request.Notes,
                request.MechanicId,
                request.Status
            }, tx, cancellationToken: ct));

        await InsertLinesAsync(conn, tx, id, request, ct);
        await RefreshSummaryAsync(conn, tx, id, ct);
        await tx.CommitAsync(ct);
        return id;
    }

    public async Task UpdateAsync(
        int id, JobCardSaveRequest request, string? customerId, byte[] rowVersion,
        JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        await LockAsync(conn, tx, id, ct);

        var rows = await conn.ExecuteAsync(new CommandDefinition(@"
UPDATE dbo.JOB_CARD
SET VehicleNo = @VehicleNo, CustomerId = @CustomerId, CustomerName = @CustomerName,
    DateOpened = @DateOpened, Complaint = @Complaint, Notes = @Notes,
    AssignedMechanicId = @MechanicId, Status = @Status
WHERE Id = @id AND RowVer = @rowVersion;",
            new
            {
                id,
                request.VehicleNo,
                CustomerId = customerId,
                request.CustomerName,
                DateOpened = request.DateOpened ?? DateTime.Today,
                request.Complaint,
                request.Notes,
                request.MechanicId,
                request.Status,
                rowVersion
            }, tx, cancellationToken: ct));

        if (rows == 0)
            throw new JobCardException(JobCardError.Conflict,
                "This job card was changed by someone else. Reload it and try again.");

        await conn.ExecuteAsync(new CommandDefinition(
            "DELETE FROM dbo.JOB_TASK WHERE JobCardId = @id; " +
            "DELETE FROM dbo.JOB_PART WHERE JobCardId = @id; " +
            "DELETE FROM dbo.JOB_LABOUR WHERE JobCardId = @id;",
            new { id }, tx, cancellationToken: ct));

        await InsertLinesAsync(conn, tx, id, request, ct);
        await RefreshSummaryAsync(conn, tx, id, ct);
        await tx.CommitAsync(ct);
    }

    public Task AssignMechanicAsync(int id, string mechanicId, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "UPDATE dbo.JOB_CARD SET AssignedMechanicId = @mechanicId WHERE Id = @id;",
            new { id, mechanicId }, false, "", ct);

    public Task SetStatusAsync(int id, string status, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "UPDATE dbo.JOB_CARD SET Status = @status WHERE Id = @id;",
            new { id, status }, false, "", ct);

    // ------------------------------------------------------------ single lines

    public Task AddTaskAsync(int id, string description, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor, @"
INSERT dbo.JOB_TASK (JobCardId, Description, IsDone, SortOrder)
SELECT @id, @description, 0, COALESCE(MAX(SortOrder), 0) + 1 FROM dbo.JOB_TASK WHERE JobCardId = @id;",
            new { id, description }, false, "", ct);

    public Task RemoveTaskAsync(int id, int taskId, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "DELETE FROM dbo.JOB_TASK WHERE Id = @taskId AND JobCardId = @id;",
            new { id, taskId }, true, "Task not found on this job card.", ct);

    public Task SetTaskDoneAsync(int id, int taskId, bool isDone, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "UPDATE dbo.JOB_TASK SET IsDone = @isDone WHERE Id = @taskId AND JobCardId = @id;",
            new { id, taskId, isDone }, true, "Task not found on this job card.", ct);

    /// <summary>Adds a part. If the same part is already on the card, the quantity is added to it.</summary>
    public Task AddPartAsync(int id, JobPartLine part, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor, @"
UPDATE dbo.JOB_PART SET Quantity = Quantity + @Quantity, UnitPrice = @UnitPrice
WHERE JobCardId = @id AND PartName = @PartName;
IF @@ROWCOUNT = 0
    INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@id, @PartName, @Quantity, @UnitPrice);",
            new { id, part.PartName, part.Quantity, part.UnitPrice }, false, "", ct);

    public Task RemovePartAsync(int id, int partId, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "DELETE FROM dbo.JOB_PART WHERE Id = @partId AND JobCardId = @id;",
            new { id, partId }, true, "Part not found on this job card.", ct);

    public Task AddLabourAsync(int id, JobLabourLine labour, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "INSERT dbo.JOB_LABOUR (JobCardId, Description, Hours, Rate) VALUES (@id, @Description, @Hours, @Rate);",
            new { id, labour.Description, labour.Hours, labour.Rate }, false, "", ct);

    public Task RemoveLabourAsync(int id, int labourId, JobCardActor actor, CancellationToken ct = default) =>
        MutateAsync(id, actor,
            "DELETE FROM dbo.JOB_LABOUR WHERE Id = @labourId AND JobCardId = @id;",
            new { id, labourId }, true, "Labour line not found on this job card.", ct);

    // ------------------------------------------------------------ completion

    /// <summary>Runs the CompleteJobCard stored procedure (one ACID transaction inside SQL Server).</summary>
    public async Task<CompletionResult> CompleteAsync(int id, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        try
        {
            return await conn.QuerySingleAsync<CompletionResult>(new CommandDefinition(
                "dbo.CompleteJobCard",
                new { JobCardId = id, CompletedBy = actor.UserName },
                commandType: CommandType.StoredProcedure,
                cancellationToken: ct));
        }
        catch (SqlException ex)
        {
            var mapped = Translate(ex);
            if (mapped is null)
                throw;
            throw mapped;
        }
    }

    // ------------------------------------------------------------ time tracking

    public async Task StartTimerAsync(int id, string mechanicId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        await LockAsync(conn, tx, id, ct);
        try
        {
            await conn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.JOB_TIME_ENTRY (JobCardId, MechanicId) VALUES (@id, @mechanicId);",
                new { id, mechanicId }, tx, cancellationToken: ct));
        }
        catch (SqlException ex) when (ex.Number is 2601 or 2627)
        {
            throw new JobCardException(JobCardError.Conflict,
                "You already have a running timer. Stop it before starting another one.");
        }

        await tx.CommitAsync(ct);
    }

    public async Task StopTimerAsync(int id, string mechanicId, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        var rows = await conn.ExecuteAsync(new CommandDefinition(
            "UPDATE dbo.JOB_TIME_ENTRY SET StoppedAt = SYSUTCDATETIME() " +
            "WHERE JobCardId = @id AND MechanicId = @mechanicId AND StoppedAt IS NULL;",
            new { id, mechanicId }, cancellationToken: ct));

        if (rows == 0)
            throw new JobCardException(JobCardError.Invalid, "You have no running timer on this job card.");
    }

    public async Task<JobTimeSummary> GetTimeAsync(int id, JobCardActor actor, CancellationToken ct = default)
    {
        var conn = await OpenAsync(actor, ct);
        var entries = await conn.QueryAsync<JobTimeEntry>(new CommandDefinition(@"
SELECT te.Id, te.JobCardId, te.MechanicId, u.FullName AS MechanicName, te.StartedAt, te.StoppedAt,
       CONVERT(decimal(9,2), DATEDIFF(SECOND, te.StartedAt, COALESCE(te.StoppedAt, SYSUTCDATETIME())) / 3600.0) AS Hours
FROM dbo.JOB_TIME_ENTRY AS te
INNER JOIN dbo.USER_ACCOUNT AS u ON u.Id = te.MechanicId
WHERE te.JobCardId = @id
ORDER BY te.StartedAt, te.Id;",
            new { id }, cancellationToken: ct));

        return new JobTimeSummary { Entries = entries.ToList() };
    }

    // ------------------------------------------------------------ helpers

    /// <summary>Locks the job card row and checks it exists and is not completed (completed cards are read-only).</summary>
    private static async Task LockAsync(DbConnection conn, DbTransaction tx, int id, CancellationToken ct)
    {
        var status = await conn.QuerySingleOrDefaultAsync<string>(new CommandDefinition(
            "SELECT Status FROM dbo.JOB_CARD WITH (UPDLOCK, ROWLOCK) WHERE Id = @id",
            new { id }, tx, cancellationToken: ct));

        if (status is null)
            throw new JobCardException(JobCardError.NotFound, "Job card not found.");
        if (status == JobCardStatus.Completed)
            throw new JobCardException(JobCardError.Locked,
                "This job card is completed and its invoice has been issued, so it can no longer be changed.");
    }

    private static Task RefreshSummaryAsync(DbConnection conn, DbTransaction tx, int id, CancellationToken ct) =>
        conn.ExecuteAsync(new CommandDefinition(
            "EXEC dbo.usp_RefreshJobCardSummary @JobCardId = @id",
            new { id }, tx, cancellationToken: ct));

    /// <summary>One small change in its own transaction: lock, change, refresh the summary, commit.</summary>
    private async Task MutateAsync(
        int id, JobCardActor actor, string sql, object args,
        bool requireRow, string notFoundMessage, CancellationToken ct)
    {
        var conn = await OpenAsync(actor, ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        await LockAsync(conn, tx, id, ct);

        var rows = await conn.ExecuteAsync(new CommandDefinition(sql, args, tx, cancellationToken: ct));
        if (requireRow && rows == 0)
            throw new JobCardException(JobCardError.NotFound, notFoundMessage);

        await RefreshSummaryAsync(conn, tx, id, ct);
        await tx.CommitAsync(ct);
    }

    private static async Task InsertLinesAsync(
        DbConnection conn, DbTransaction tx, int id, JobCardSaveRequest request, CancellationToken ct)
    {
        if (request.Tasks.Count > 0)
            await conn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.JOB_TASK (JobCardId, Description, IsDone, SortOrder) VALUES (@JobCardId, @Description, @IsDone, @SortOrder)",
                request.Tasks.Select((task, index) => new
                {
                    JobCardId = id,
                    task.Description,
                    task.IsDone,
                    SortOrder = index
                }), tx, cancellationToken: ct));

        if (request.Parts.Count > 0)
            await conn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@JobCardId, @PartName, @Quantity, @UnitPrice)",
                request.Parts.Select(part => new
                {
                    JobCardId = id,
                    part.PartName,
                    part.Quantity,
                    part.UnitPrice
                }), tx, cancellationToken: ct));

        if (request.Labour.Count > 0)
            await conn.ExecuteAsync(new CommandDefinition(
                "INSERT dbo.JOB_LABOUR (JobCardId, Description, Hours, Rate) VALUES (@JobCardId, @Description, @Hours, @Rate)",
                request.Labour.Select(line => new
                {
                    JobCardId = id,
                    line.Description,
                    line.Hours,
                    line.Rate
                }), tx, cancellationToken: ct));
    }

    /// <summary>Maps the custom SQL error numbers used by CompleteJobCard and its trigger.</summary>
    private static JobCardException? Translate(SqlException ex) => ex.Number switch
    {
        50001 => new JobCardException(JobCardError.NotFound, "Job card not found."),
        50002 => new JobCardException(JobCardError.Locked, "This job card is already completed."),
        50003 or 50010 => new JobCardException(JobCardError.OutOfStock, ex.Message),
        2601 or 2627 => new JobCardException(JobCardError.Conflict,
            "The invoice could not be created because an invoice with this number already exists."),
        _ => null
    };

    private static string? Clean(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    // Small row types used only for reading.
    private sealed class StockRow
    {
        public decimal Quantity { get; set; }
        public decimal UnitPrice { get; set; }
    }

    private sealed class TaskRow : JobTaskLine
    {
        public int JobCardId { get; set; }
    }

    private sealed class PartRow : JobPartLine
    {
        public int JobCardId { get; set; }
    }

    private sealed class LabourRow : JobLabourLine
    {
        public int JobCardId { get; set; }
    }
}
