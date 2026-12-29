using System.Data;
using AutoTrack.Models;
using AutoTrack.Models.Quotation;
using Dapper;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace AutoTrack.Data;

public sealed class QuotationRepository(AutoTrackDbContext db)
{
    private readonly IDbConnection connection = db.Database.GetDbConnection();

    private const string Summary = """
        SELECT Id, QuoteNo, CustomerId, CustomerName, CustomerEmail, CustomerPhone,
               VehicleId, VehicleNo, VehicleModel, CustomerRequest, Mileage, Notes,
               Status, CreatedAt AS DateCreated, ExpiryDate, ExpiresAt, DiscountPercent, DiscountApprovedAt,
               IncludeVat, PartsSubtotal,
               LabourSubtotal, NetSubtotal, DiscountAmount, VatAmount, GrandTotal,
               RowVer AS RowVersion, ConvertedJobCardId, ConvertedJobCardNo
        FROM dbo.vw_QuotationSummary
        WHERE (@CustomerId IS NULL OR (CustomerId = @CustomerId AND Status <> N'Draft'))
        """;

    private Task ExpireAsync(string? customerId, int? id = null) =>
        connection.ExecuteAsync("dbo.ExpireQuotations", new { CustomerId = customerId, QuotationId = id },
            commandType: CommandType.StoredProcedure);

    public async Task<List<QuotationViewModel>> ListAsync(QuotationSearch filter, string? customerId)
    {
        await ExpireAsync(customerId);
        var rows = await connection.QueryAsync<QuotationViewModel>(Summary + """

            AND (@Status IS NULL OR Status = @Status)
            AND (@Search IS NULL OR CHARINDEX(@Search, QuoteNo) > 0
                 OR CHARINDEX(@Search, VehicleNo) > 0 OR CHARINDEX(@Search, CustomerName) > 0)
            ORDER BY CreatedAt DESC, Id DESC;
            """, new { CustomerId = customerId, filter.Status, Search = filter.Search?.Trim() });
        return rows.AsList();
    }

    public async Task<QuotationDetail?> GetAsync(int id, string? customerId)
    {
        await ExpireAsync(customerId, id);
        // Keep the header and its lines consistent while a staff member edits a draft.
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.RepeatableRead);
        var tx = transaction.GetDbTransaction();
        var quote = await connection.QuerySingleOrDefaultAsync<QuotationDetail>(
            Summary + " AND Id = @Id", new { Id = id, CustomerId = customerId }, tx);
        if (quote == null) return null;

        quote.Items = (await connection.QueryAsync<QuotationLine>("""
            SELECT LineNumber, ItemType, Description, Quantity, UnitPrice, LineTotal
            FROM dbo.QUOTATION_ITEM WHERE QuotationId = @Id ORDER BY LineNumber;
            """, new { Id = id }, tx)).AsList();

        if (customerId == null)
        {
            quote.Audit = (await connection.QueryAsync<QuotationAuditEntry>("""
                SELECT OccurredAt, ActorUsername, Action, OldStatus, NewStatus, OldGrandTotal,
                       NewGrandTotal, OldDiscountApprovedAt, NewDiscountApprovedAt, OldJobCardId, NewJobCardId
                FROM dbo.vw_QuotationAudit WHERE QuotationId = @Id ORDER BY AuditId DESC;
                """, new { Id = id }, tx)).AsList();
        }

        await transaction.CommitAsync();
        return quote;
    }

    public async Task<List<QuotationMonthlyReport>> MonthlyReportAsync(DateTime firstMonth)
    {
        // Keep empty months in the dashboard series. An unanswered month has no acceptance rate.
        var rows = await connection.QueryAsync<QuotationMonthlyReport>("""
            WITH Months AS
            (
                SELECT DATEADD(month, n, DATEFROMPARTS(@FirstYear, @FirstMonth, 1)) AS MonthStart
                FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11)) AS monthNumbers(n)
            )
            SELECT CONVERT(char(7), m.MonthStart, 126) AS Month,
                   COALESCE(s.QuotationCount, 0) AS QuotationCount,
                   COALESCE(s.AcceptedCount, 0) AS AcceptedCount,
                   COALESCE(s.RejectedCount, 0) AS RejectedCount,
                   COALESCE(s.QuotedValue, 0) AS TotalQuotedValue,
                   s.AcceptanceRatePercent
            FROM Months AS m
            LEFT JOIN dbo.vw_QuotationMonthlyStats AS s ON s.MonthStart = m.MonthStart
            ORDER BY m.MonthStart;
            """, new { FirstYear = firstMonth.Year, FirstMonth = firstMonth.Month });
        return rows.AsList();
    }

    public async Task<List<QuotationRevisionSummary>> RevisionsAsync(int id)
    {
        var rows = await connection.QueryAsync<QuotationRevisionSummary>("""
            SELECT VersionNo, SavedAt, SavedBy, GrandTotal
            FROM dbo.QUOTATION_REVISION WHERE QuotationId = @Id ORDER BY VersionNo DESC;
            """, new { Id = id });
        return rows.AsList();
    }

    public async Task<QuotationRevision?> RevisionAsync(int id, int version)
    {
        using var results = await connection.QueryMultipleAsync("""
            SELECT r.*, q.QuoteNo
            FROM dbo.QUOTATION_REVISION AS r
            INNER JOIN dbo.QUOTATION AS q ON q.Id = r.QuotationId
            WHERE r.QuotationId = @Id AND r.VersionNo = @Version;

            SELECT LineNumber, ItemType, Description, Quantity, UnitPrice, LineTotal
            FROM dbo.QUOTATION_REVISION_ITEM
            WHERE QuotationId = @Id AND VersionNo = @Version ORDER BY LineNumber;
            """, new { Id = id, Version = version });
        var revision = await results.ReadSingleOrDefaultAsync<QuotationRevision>();
        if (revision != null)
            revision.Items = (await results.ReadAsync<QuotationLine>()).AsList();
        return revision;
    }

    public async Task<List<QuotationCustomer>> CustomersAsync()
    {
        var rows = await connection.QueryAsync<QuotationCustomer>("""
            SELECT u.Id, u.FullName, u.Email
            FROM dbo.USER_ACCOUNT AS u
            INNER JOIN dbo.AspNetUserRoles AS ur ON ur.UserId = u.Id
            INNER JOIN dbo.AspNetRoles AS r ON r.Id = ur.RoleId
            WHERE u.IsActive = 1 AND r.NormalizedName = N'CUSTOMER'
            ORDER BY u.FullName, u.Id;
            """);
        return rows.AsList();
    }

    public async Task<List<QuotationVehicle>> VehiclesAsync(string customerId)
    {
        var rows = await connection.QueryAsync<QuotationVehicle>("""
            SELECT v.Id, v.VehicleNo, v.Model
            FROM dbo.CUSTOMER_VEHICLE AS v
            INNER JOIN dbo.USER_ACCOUNT AS u ON u.Id = v.CustomerId
            INNER JOIN dbo.AspNetUserRoles AS ur ON ur.UserId = u.Id
            INNER JOIN dbo.AspNetRoles AS r ON r.Id = ur.RoleId
            WHERE v.CustomerId = @CustomerId AND u.IsActive = 1 AND r.NormalizedName = N'CUSTOMER'
            ORDER BY v.VehicleNo;
            """, new { CustomerId = customerId });
        return rows.AsList();
    }

    public async Task<int> SaveAsync(int? id, QuotationSaveRequest request)
    {
        using var items = new DataTable();
        items.Columns.Add("LineNumber", typeof(int));
        items.Columns.Add("ItemType", typeof(string));
        items.Columns.Add("Description", typeof(string));
        items.Columns.Add("Quantity", typeof(decimal));
        items.Columns.Add("UnitPrice", typeof(decimal));
        foreach (var line in request.Items)
            items.Rows.Add(items.Rows.Count + 1, line.ItemType, line.Description.Trim(), line.Quantity, line.UnitPrice);

        return await connection.QuerySingleAsync<int>("dbo.SaveQuotation", new
        {
            QuotationId = id,
            ExpectedRowVer = request.RowVersion,
            request.CustomerId,
            request.VehicleId,
            CustomerRequest = request.CustomerRequest.Trim(),
            request.Mileage,
            request.Notes,
            request.DiscountPercent,
            request.IncludeVat,
            Items = items.AsTableValuedParameter("dbo.QuotationItemInput")
        }, commandType: CommandType.StoredProcedure);
    }

    public Task ApproveDiscountAsync(int id, string ownerId, byte[] rowVersion) =>
        connection.ExecuteAsync("dbo.ApproveQuotationDiscount",
            new { QuotationId = id, OwnerId = ownerId, ExpectedRowVer = rowVersion },
            commandType: CommandType.StoredProcedure);

    public Task SendAsync(int id) =>
        connection.ExecuteAsync("dbo.SendQuotation", new { QuotationId = id },
            commandType: CommandType.StoredProcedure);

    public Task<QuotationDecision> RespondAsync(int id, string customerId, string? username, bool accept) =>
        // Customer pages use /Quotation, outside the shared audit middleware's route prefixes.
        // Set the actor on the same SQL session as the decision and restore its previous value.
        connection.QuerySingleAsync<QuotationDecision>("""
            DECLARE @PreviousActor sql_variant = SESSION_CONTEXT(N'ActorUsername');
            EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @Actor;
            BEGIN TRY
                EXEC dbo.RespondToQuotation @QuotationId, @CustomerId, @Accept;
            END TRY
            BEGIN CATCH
                EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
                THROW;
            END CATCH;
            EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
            """, new { QuotationId = id, CustomerId = customerId, Actor = username ?? customerId, Accept = accept });
}
