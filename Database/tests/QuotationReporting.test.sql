-- Run after startup has installed the quotation scripts. All fixtures roll back.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;

DECLARE @PreviousActor sql_variant = SESSION_CONTEXT(N'ActorUsername');
DECLARE @Impersonating bit = 0;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @CustomerId nvarchar(450) = CONVERT(nvarchar(36), NEWID());
    DECLARE @VehicleNo nvarchar(15) = LEFT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 15);
    DECLARE @Today date = CONVERT(date, SYSUTCDATETIME());
    DECLARE @ExpiryDate date = DATEADD(day, 14, @Today);
    DECLARE @MonthStart date = DATEFROMPARTS(YEAR(@Today), MONTH(@Today), 1);
    DECLARE @BeforeCount bigint = COALESCE((SELECT QuotationCount FROM dbo.vw_QuotationMonthlyStats
                                            WHERE MonthStart = @MonthStart), 0);
    DECLARE @BeforeAccepted bigint = COALESCE((SELECT AcceptedCount FROM dbo.vw_QuotationMonthlyStats
                                               WHERE MonthStart = @MonthStart), 0);
    DECLARE @BeforeRejected bigint = COALESCE((SELECT RejectedCount FROM dbo.vw_QuotationMonthlyStats
                                               WHERE MonthStart = @MonthStart), 0);
    DECLARE @BeforeQuoted decimal(30,2) = COALESCE((SELECT QuotedValue FROM dbo.vw_QuotationMonthlyStats
                                                    WHERE MonthStart = @MonthStart), 0);
    DECLARE @BeforeValue decimal(30,2) = COALESCE((SELECT AcceptedValue FROM dbo.vw_QuotationMonthlyStats
                                                   WHERE MonthStart = @MonthStart), 0);

    INSERT dbo.USER_ACCOUNT
        (Id, FullName, IsActive, EmailConfirmed, PhoneNumberConfirmed, TwoFactorEnabled, LockoutEnabled, AccessFailedCount)
    VALUES (@CustomerId, N'Quotation reporting test', 1, 0, 0, 0, 0, 0);
    INSERT dbo.AspNetUserRoles (UserId, RoleId)
    SELECT @CustomerId, Id FROM dbo.AspNetRoles WHERE NormalizedName = N'CUSTOMER';
    INSERT dbo.CUSTOMER_VEHICLE (VehicleNo, CustomerId) VALUES (@VehicleNo, @CustomerId);
    DECLARE @VehicleId int = CONVERT(int, SCOPE_IDENTITY());

    CREATE USER zz_quote_test_frontdesk WITHOUT LOGIN;
    CREATE USER zz_quote_test_owner WITHOUT LOGIN;
    CREATE USER zz_quote_test_customer WITHOUT LOGIN;
    ALTER ROLE role_frontdesk ADD MEMBER zz_quote_test_frontdesk;
    ALTER ROLE role_owner ADD MEMBER zz_quote_test_owner;
    ALTER ROLE role_customer ADD MEMBER zz_quote_test_customer;

    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = N'quotation-test-staff';
    EXECUTE AS USER = N'zz_quote_test_frontdesk';
    SET @Impersonating = 1;

    IF HAS_PERMS_BY_NAME(N'dbo.QUOTATION', N'OBJECT', N'SELECT') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.QUOTATION_REVISION', N'OBJECT', N'UPDATE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.QUOTATION_REVISION_ITEM', N'OBJECT', N'DELETE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.CaptureQuotationRevision', N'OBJECT', N'EXECUTE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.QUOTATION_ITEM', N'OBJECT', N'UPDATE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.ApproveQuotationDiscount', N'OBJECT', N'EXECUTE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.vw_QuotationMonthlyStats', N'OBJECT', N'SELECT') <> 0
        THROW 51992, 'Front desk has excessive database permissions.', 1;

    DECLARE @Items dbo.QuotationItemInput;
    DECLARE @Saved table (Id int);
    INSERT @Items VALUES (1, N'Part', N'Test brake pad', 1, 100), (2, N'Labour', N'Inspect brakes', 1, 50);
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Inspect brakes', NULL, NULL, @ExpiryDate, 0, 0, @Items;
    DECLARE @QuoteId int = (SELECT Id FROM @Saved);
    DECLARE @RowVer binary(8) = (SELECT RowVer FROM dbo.vw_QuotationSummary WHERE Id = @QuoteId);
    DELETE FROM @Saved;
    UPDATE @Items SET UnitPrice = 125 WHERE LineNumber = 1;
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Inspect brakes', NULL, NULL, @ExpiryDate, 0, 0,
        @Items, @QuoteId, @RowVer;
    EXEC dbo.SendQuotation @QuoteId;

    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION WHERE QuotationId = @QuoteId
                   AND VersionNo = 2 AND SavedBy = N'quotation-test-staff' AND GrandTotal = 175)
        OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION_ITEM WHERE QuotationId = @QuoteId
                       AND VersionNo = 1 AND UnitPrice = 100)
        THROW 51992, 'Staff could not read the saved revision history.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @QuoteId
                   AND ActorUsername = N'quotation-test-staff' AND OldStatus = N'Draft' AND NewStatus = N'Sent')
        OR NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @QuoteId
                       AND OldGrandTotal = 150 AND NewGrandTotal = 175)
        THROW 51992, 'The audit trigger did not record the price or status change.', 1;

    REVERT;
    SET @Impersonating = 0;

    EXECUTE AS USER = N'zz_quote_test_customer';
    SET @Impersonating = 1;
    IF HAS_PERMS_BY_NAME(N'dbo.vw_QuotationSummary', N'OBJECT', N'SELECT') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.QUOTATION_REVISION', N'OBJECT', N'SELECT') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.QUOTATION_REVISION_ITEM', N'OBJECT', N'SELECT') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.ApproveQuotationDiscount', N'OBJECT', N'EXECUTE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.vw_QuotationAudit', N'OBJECT', N'SELECT') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.RespondToQuotation', N'OBJECT', N'EXECUTE') <> 0
        OR HAS_PERMS_BY_NAME(N'dbo.ConvertQuotationToJobCard', N'OBJECT', N'EXECUTE') <> 0
        THROW 51992, 'The customer SQL role can bypass the application identity checks.', 1;
    REVERT;
    SET @Impersonating = 0;

    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = N'quotation-test-customer';
    DECLARE @Result table (Id int, Status nvarchar(8), JobCardId int, JobNo nvarchar(30));
    INSERT @Result EXEC dbo.RespondToQuotation @QuoteId, @CustomerId, 1;
    DECLARE @JobId int = (SELECT JobCardId FROM @Result);
    DECLARE @JobNo nvarchar(30) = (SELECT JobNo FROM @Result);

    IF NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationSummary WHERE Id = @QuoteId
        AND VehicleNo = @VehicleNo AND CustomerName = N'Quotation reporting test'
        AND ConvertedJobCardId = @JobId AND ConvertedJobCardNo = @JobNo AND GrandTotal = 175)
        OR NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @QuoteId
                       AND ActorUsername = N'quotation-test-customer' AND OldStatus = N'Sent' AND NewStatus = N'Accepted')
        OR NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @QuoteId
                       AND OldJobCardId IS NULL AND NewJobCardId = @JobId)
        THROW 51992, 'The summary or audit is missing the accepted quotation or job link.', 1;

    EXECUTE AS USER = N'zz_quote_test_owner';
    SET @Impersonating = 1;
    IF HAS_PERMS_BY_NAME(N'dbo.ApproveQuotationDiscount', N'OBJECT', N'EXECUTE') <> 1
        THROW 51992, 'The Owner cannot approve discounts.', 1;
    DECLARE @ExpectedRate decimal(5,2) = 100.0 * (@BeforeAccepted + 1) / (@BeforeAccepted + @BeforeRejected + 1);
    IF NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationMonthlyStats WHERE MonthStart = @MonthStart
                   AND QuotationCount = @BeforeCount + 1 AND AcceptedCount = @BeforeAccepted + 1
                   AND QuotedValue = @BeforeQuoted + 175 AND AcceptedValue = @BeforeValue + 175
                   AND AcceptanceRatePercent = @ExpectedRate)
        THROW 51992, 'The monthly view did not include the accepted quotation.', 1;
    REVERT;
    SET @Impersonating = 0;

    ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
    PRINT 'PASS: quotation audit, workflow actor, summary join, monthly aggregation, and role permissions.';
END TRY
BEGIN CATCH
    IF @Impersonating = 1 REVERT;
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
    THROW;
END CATCH;
GO
