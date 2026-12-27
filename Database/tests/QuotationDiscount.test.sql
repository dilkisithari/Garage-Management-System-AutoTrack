-- Run after application startup. The fixtures are rolled back, including audit rows.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @CustomerId nvarchar(450) = CONVERT(nvarchar(36), NEWID());
    DECLARE @OwnerId nvarchar(450) = CONVERT(nvarchar(36), NEWID());
    INSERT dbo.USER_ACCOUNT
        (Id, FullName, IsActive, EmailConfirmed, PhoneNumberConfirmed, TwoFactorEnabled, LockoutEnabled, AccessFailedCount)
    VALUES (@CustomerId, N'Discount test customer', 1, 0, 0, 0, 0, 0),
           (@OwnerId, N'Discount test owner', 1, 0, 0, 0, 0, 0);
    INSERT dbo.AspNetUserRoles (UserId, RoleId)
    SELECT CASE WHEN NormalizedName = N'OWNER' THEN @OwnerId ELSE @CustomerId END, Id
    FROM dbo.AspNetRoles WHERE NormalizedName IN (N'CUSTOMER', N'OWNER');
    INSERT dbo.CUSTOMER_VEHICLE (VehicleNo, CustomerId)
    VALUES (LEFT(REPLACE(@CustomerId, N'-', N''), 15), @CustomerId);
    DECLARE @VehicleId int = CONVERT(int, SCOPE_IDENTITY());
    DECLARE @Items dbo.QuotationItemInput;
    INSERT @Items VALUES (1, N'Part', N'Brake pad', 1, 100);
    DECLARE @Saved table (Id int);
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL, NULL, 10, 0, @Items;
    DECLARE @Id int = (SELECT Id FROM @Saved);
    EXEC dbo.SendQuotation @Id;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND Status = N'Sent' AND DiscountApprovedAt IS NULL)
        THROW 51994, 'Exactly 10% should be allowed without approval.', 1;

    DELETE FROM @Saved;
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL, NULL, 10.01, 0, @Items;
    SET @Id = (SELECT Id FROM @Saved);
    DECLARE @Version binary(8) = (SELECT RowVer FROM dbo.QUOTATION WHERE Id = @Id);
    EXEC dbo.ApproveQuotationDiscount @Id, @OwnerId, @Version;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND DiscountApprovedById = @OwnerId
                   AND DiscountApprovedAt IS NOT NULL AND RowVer <> @Version)
        THROW 51994, 'The approved draft must record the Owner and advance its version.', 1;

    SELECT @Version = RowVer FROM dbo.QUOTATION WHERE Id = @Id;
    UPDATE @Items SET UnitPrice = 125;
    DELETE FROM @Saved;
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL, NULL,
        10.01, 0, @Items, @Id, @Version;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND DiscountApprovedAt IS NULL
                   AND DiscountApprovedById IS NULL)
        THROW 51994, 'An edit must clear the approval.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @Id
                   AND OldDiscountApprovedAt IS NULL AND NewDiscountApprovedAt IS NOT NULL)
        OR NOT EXISTS (SELECT 1 FROM dbo.vw_QuotationAudit WHERE QuotationId = @Id
                       AND OldDiscountApprovedAt IS NOT NULL AND NewDiscountApprovedAt IS NULL)
        THROW 51994, 'Approval and its removal must be visible in the audit trail.', 1;

    SELECT @Version = RowVer FROM dbo.QUOTATION WHERE Id = @Id;
    EXEC dbo.ApproveQuotationDiscount @Id, @OwnerId, @Version;
    EXEC dbo.SendQuotation @Id;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @Id AND Status = N'Sent' AND DiscountApprovedById = @OwnerId)
        THROW 51994, 'An approved quotation should be sent.', 1;
    PRINT 'PASS: discount threshold, Owner approval, edit reset, audit and sending.';

    -- The trigger must also reject a direct status change outside the send procedure.
    DELETE FROM @Saved;
    INSERT @Saved EXEC dbo.SaveQuotation @CustomerId, @VehicleId, N'Check brakes', NULL, NULL, NULL, 15, 0, @Items;
    SET @Id = (SELECT Id FROM @Saved);
    BEGIN TRY
        UPDATE dbo.QUOTATION SET Status = N'Sent' WHERE Id = @Id;
        THROW 51994, 'A direct update bypassed approval.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 51002 THROW;
    END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'PASS: the SQL trigger blocked a direct unapproved send.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
