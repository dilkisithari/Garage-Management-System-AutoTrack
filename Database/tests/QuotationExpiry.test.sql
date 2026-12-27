-- Run after application startup. All test rows and audit entries are rolled back.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @Now datetime2 = SYSUTCDATETIME();
    DECLARE @CustomerId nvarchar(450) = CONVERT(nvarchar(36), NEWID());
    INSERT dbo.USER_ACCOUNT
        (Id, FullName, IsActive, EmailConfirmed, PhoneNumberConfirmed, TwoFactorEnabled, LockoutEnabled, AccessFailedCount)
    VALUES (@CustomerId, N'Quotation expiry test', 1, 0, 0, 0, 0, 0);
    INSERT dbo.AspNetUserRoles (UserId, RoleId)
    SELECT @CustomerId, Id FROM dbo.AspNetRoles WHERE NormalizedName = N'CUSTOMER';
    INSERT dbo.CUSTOMER_VEHICLE (VehicleNo, CustomerId)
    VALUES (LEFT(REPLACE(@CustomerId, N'-', N''), 15), @CustomerId);
    DECLARE @VehicleId int = CONVERT(int, SCOPE_IDENTITY());

    DECLARE @Items dbo.QuotationItemInput;
    INSERT @Items VALUES (1, N'Part', N'Brake pad', 2, 100);
    DECLARE @Saved table (Id int);
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL,
        '2099-01-01', 0, 0, @Items;
    DECLARE @Id int = (SELECT Id FROM @Saved);
    DECLARE @Version binary(8), @Deadline datetime2;
    SELECT @Version = RowVer, @Deadline = ExpiresAt FROM dbo.QUOTATION WHERE Id = @Id;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND ExpiresAt = DATEADD(day, 14, CreatedAt))
        THROW 51993, 'New quotations must expire exactly 14 days after creation.', 1;

    EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Edit brakes', NULL, NULL, '2099-01-01',
        0, 0, @Items, @Id, @Version;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND ExpiresAt = @Deadline)
        THROW 51993, 'Editing changed the expiry deadline.', 1;
    EXEC dbo.SendQuotation @Id;

    -- Simulate old records without waiting 14 days. Leave the new Sent quote as a control.
    DECLARE @Old datetime2 = DATEADD(day, -14, @Now);
    INSERT dbo.QUOTATION
        (QuoteNo, CustomerId, VehicleId, CustomerRequest, CreatedAt, ExpiryDate, Status,
         DiscountPercent, IncludeVat, PartsSubtotal, LabourSubtotal, DiscountAmount, VatAmount)
    SELECT CONCAT(N'QT-expiry-', Status), @CustomerId, @VehicleId, N'Expiry test', @Old,
           CONVERT(date, @Now), Status, 0, 0, 0, 0, 0, 0
    FROM (VALUES (N'Sent'), (N'Draft'), (N'Accepted'), (N'Rejected')) AS fixtures(Status);
    DECLARE @OldId int = (SELECT Id FROM dbo.QUOTATION WHERE CustomerId = @CustomerId AND Status = N'Sent' AND Id <> @Id);

    EXEC dbo.ExpireQuotations @QuotationId = @OldId, @CustomerId = N'another customer';
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @OldId AND Status = N'Sent')
        THROW 51993, 'A different customer triggered an expiry outside their scope.', 1;

    EXEC dbo.ExpireQuotations @CustomerId = @CustomerId;
    EXEC dbo.ExpireQuotations @CustomerId = @CustomerId;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @OldId AND Status = N'Expired' AND ConvertedJobCardId IS NULL)
        OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND Status = N'Sent')
        OR (SELECT COUNT(*) FROM dbo.QUOTATION WHERE CustomerId = @CustomerId
            AND Status IN (N'Draft', N'Accepted', N'Rejected')) <> 3
        THROW 51993, 'Only overdue Sent quotations should expire.', 1;
    IF (SELECT COUNT(*) FROM dbo.vw_QuotationAudit WHERE QuotationId = @OldId
        AND OldStatus = N'Sent' AND NewStatus = N'Expired' AND ActorUsername = N'System (quotation expiry)') <> 1
        THROW 51993, 'The expiry must produce exactly one system audit entry.', 1;

    ROLLBACK TRANSACTION;
    PRINT 'PASS: 14-day deadline, edit protection, scoped expiry, status rules and single audit entry.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
