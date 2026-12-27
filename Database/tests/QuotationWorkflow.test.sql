-- Run against a disposable AutoTrack_QuotationTest* database initialized by the app.
-- The test creates sample quotations and temporarily installs a failure trigger.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;

IF DB_NAME() NOT LIKE N'AutoTrack[_]QuotationTest%'
    THROW 51990, 'Run this test only in a disposable AutoTrack_QuotationTest database.', 1;
GO

DECLARE @CustomerId nvarchar(450) = CONVERT(nvarchar(36), NEWID());
DECLARE @CustomerRoleId nvarchar(450) = (SELECT Id FROM dbo.AspNetRoles WHERE NormalizedName = N'CUSTOMER');
DECLARE @VehicleNo nvarchar(15) = LEFT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 15);
DECLARE @ExpiryDate date = DATEADD(day, 14, SYSUTCDATETIME());

BEGIN TRANSACTION;
INSERT dbo.USER_ACCOUNT
    (Id, FullName, IsActive, EmailConfirmed, PhoneNumberConfirmed, TwoFactorEnabled, LockoutEnabled, AccessFailedCount)
VALUES (@CustomerId, N'Quotation workflow test', 1, 0, 0, 0, 0, 0);
INSERT dbo.AspNetUserRoles (UserId, RoleId) VALUES (@CustomerId, @CustomerRoleId);
INSERT dbo.CUSTOMER_VEHICLE (VehicleNo, CustomerId) VALUES (@VehicleNo, @CustomerId);
DECLARE @VehicleId int = CONVERT(int, SCOPE_IDENTITY());

DECLARE @Items dbo.QuotationItemInput;
INSERT @Items VALUES (1, N'Part', N'Brake pad', 2, 100), (2, N'Labour', N'Fit pads', 1.25, 9.88);
DECLARE @Saved table (Id int);
INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL, @ExpiryDate, 10, 1, @Items;
DECLARE @QuoteId int = (SELECT Id FROM @Saved);
IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuoteId AND GrandTotal = 225.51 AND Status = N'Draft')
    THROW 51990, 'Draft status or server totals were incorrect.', 1;

DECLARE @RowVer binary(8) = (SELECT RowVer FROM dbo.QUOTATION WHERE Id = @QuoteId);
UPDATE @Items SET UnitPrice = 125 WHERE LineNumber = 1;
DELETE FROM @Saved;
INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Fit new brake pads', NULL, NULL,
    @ExpiryDate, 10, 1, @Items, @QuoteId, @RowVer;
IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuoteId AND GrandTotal = 278.61 AND RowVer <> @RowVer)
    THROW 51990, 'Updating a draft did not recalculate its total or advance its version.', 1;
COMMIT TRANSACTION;

BEGIN TRY
    EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Stale edit', NULL, NULL, @ExpiryDate, 10, 1, @Items, @QuoteId, @RowVer;
    THROW 51990, 'A stale edit was accepted.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51003 THROW;
END CATCH;

-- A duplicate part fails after the header has been updated and the old lines deleted.
DECLARE @CurrentVersion binary(8) = (SELECT RowVer FROM dbo.QUOTATION WHERE Id = @QuoteId);
INSERT @Items VALUES (3, N'Part', N'Brake pad', 1, 110);
BEGIN TRY
    EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Invalid edit', NULL, NULL, @ExpiryDate,
        10, 1, @Items, @QuoteId, @CurrentVersion;
    THROW 51990, 'An edit with a duplicate part was accepted.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() NOT IN (2601, 2627) THROW;
END CATCH;
DELETE FROM @Items WHERE LineNumber = 3;

IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuoteId AND RowVer = @CurrentVersion
               AND CustomerRequest = N'Fit new brake pads' AND GrandTotal = 278.61)
    OR (SELECT COUNT(*) FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuoteId) <> 2
    THROW 51990, 'The failed edit changed the live quotation.', 1;

EXEC dbo.SendQuotation @QuoteId;
BEGIN TRY
    EXEC dbo.RespondToQuotation @QuoteId, N'another customer', 1;
    THROW 51990, 'Another customer accepted the quotation.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51001 THROW;
END CATCH;

BEGIN TRY
    EXEC dbo.ConvertQuotationToJobCard @QuoteId;
    THROW 51990, 'A sent quotation was converted without acceptance.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51002 THROW;
END CATCH;

DECLARE @Result table (Id int, Status nvarchar(8), JobCardId int, JobNo nvarchar(30));
INSERT @Result EXEC dbo.RespondToQuotation @QuoteId, @CustomerId, 1;
DECLARE @JobId int = (SELECT JobCardId FROM @Result WHERE Id = @QuoteId AND Status = N'Accepted');

IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuoteId AND Status = N'Accepted' AND ConvertedJobCardId = @JobId)
    OR NOT EXISTS (SELECT 1 FROM dbo.JOB_CARD WHERE Id = @JobId AND Status = N'Pending'
                   AND VehicleNo = @VehicleNo AND CustomerId = @CustomerId AND TotalCost = 262.35
                   AND AssignedMechanicId IS NULL)
    OR NOT EXISTS (SELECT 1 FROM dbo.JOB_PART WHERE JobCardId = @JobId
                   AND PartName = N'Brake pad' AND Quantity = 2 AND UnitPrice = 125)
    OR NOT EXISTS (SELECT 1 FROM dbo.JOB_LABOUR WHERE JobCardId = @JobId
                   AND Description = N'Fit pads' AND Hours = 1.25 AND Rate = 9.88)
    THROW 51990, 'Acceptance did not copy and link the expected job card.', 1;

DELETE FROM @Result;
INSERT @Result EXEC dbo.RespondToQuotation @QuoteId, @CustomerId, 1;
IF NOT EXISTS (SELECT 1 FROM @Result WHERE JobCardId = @JobId)
    OR (SELECT COUNT(*) FROM dbo.JOB_CARD WHERE CustomerId = @CustomerId) <> 1
    THROW 51990, 'A retry did not return the original job card.', 1;

IF (SELECT COUNT(*) FROM dbo.QUOTATION_REVISION WHERE QuotationId = @QuoteId) <> 2
    OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION WHERE QuotationId = @QuoteId
                   AND VersionNo = 1 AND CustomerRequest = N'Check brakes' AND GrandTotal = 225.51)
    OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION WHERE QuotationId = @QuoteId
                   AND VersionNo = 2 AND CustomerRequest = N'Fit new brake pads' AND GrandTotal = 278.61)
    OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION_ITEM WHERE QuotationId = @QuoteId
                   AND VersionNo = 1 AND ItemType = N'Part' AND UnitPrice = 100)
    OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_REVISION_ITEM WHERE QuotationId = @QuoteId
                   AND VersionNo = 2 AND ItemType = N'Part' AND UnitPrice = 125)
    OR (SELECT COUNT(*) FROM dbo.QUOTATION_REVISION_ITEM WHERE QuotationId = @QuoteId AND ItemType = N'Labour') <> 2
    THROW 51990, 'Revisions must preserve both successful saves and exclude failed edits and status changes.', 1;
PRINT 'PASS: revision headers, original lines, failed edits and status changes.';

DELETE FROM @Saved;
INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Declined job', NULL, NULL, @ExpiryDate, 0, 0, @Items;
DECLARE @RejectedId int = (SELECT Id FROM @Saved);
EXEC dbo.SendQuotation @RejectedId;
EXEC dbo.RespondToQuotation @RejectedId, @CustomerId, 0;
IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @RejectedId
               AND Status = N'Rejected' AND ConvertedJobCardId IS NULL)
    OR (SELECT COUNT(*) FROM dbo.JOB_CARD WHERE CustomerId = @CustomerId) <> 1
    THROW 51990, 'Rejecting a quotation created a job or left the wrong status.', 1;

PRINT 'PASS: server totals, stale edit, ownership, accept, reject, and one-time conversion.';

-- Fail after the job header is inserted, while the customer response is still in progress.
DELETE FROM @Saved;
UPDATE @Items SET Description = N'Option 5 rollback fixture' WHERE LineNumber = 1;
INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Rollback job', NULL, NULL, @ExpiryDate, 0, 0, @Items;
DECLARE @RollbackId int = (SELECT Id FROM @Saved);
EXEC dbo.SendQuotation @RollbackId;

EXEC(N'CREATE TRIGGER dbo.trg_QuotationTest_ForceCopyFailure ON dbo.JOB_PART AFTER INSERT AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted WHERE PartName = N''Option 5 rollback fixture'')
        THROW 51991, ''Simulated failure while copying a part.'', 1;
END;');

BEGIN TRY
    BEGIN TRY
        EXEC dbo.RespondToQuotation @RollbackId, @CustomerId, 1;
        THROW 51990, 'The forced conversion failure did not occur.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 51991 THROW;
    END CATCH;

    IF @@TRANCOUNT <> 0
        OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @RollbackId
                       AND Status = N'Sent' AND ConvertedJobCardId IS NULL)
        OR (SELECT COUNT(*) FROM dbo.JOB_CARD WHERE CustomerId = @CustomerId) <> 1
        THROW 51990, 'Conversion failure left an accepted quotation or an extra job.', 1;

    DROP TRIGGER dbo.trg_QuotationTest_ForceCopyFailure;
    PRINT 'PASS: a part-copy failure rolled back the response and the new job card.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    DROP TRIGGER IF EXISTS dbo.trg_QuotationTest_ForceCopyFailure;
    THROW;
END CATCH;
GO
