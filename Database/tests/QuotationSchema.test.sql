-- Run after the quotation schema scripts. Test rows are rolled back.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT OFF;

BEGIN TRANSACTION;
BEGIN TRY
    IF OBJECT_ID(N'dbo.seq_QuotationNo', N'SO') IS NULL OR TYPE_ID(N'dbo.QuotationItemInput') IS NULL
        THROW 51000, 'Quotation sequence or item type is missing.', 1;

    DECLARE @customer nvarchar(450) = CONVERT(nvarchar(36), NEWID());
    INSERT dbo.USER_ACCOUNT
        (Id, FullName, IsActive, EmailConfirmed, PhoneNumberConfirmed, TwoFactorEnabled, LockoutEnabled, AccessFailedCount)
    VALUES (@customer, N'Quotation schema test', 1, 0, 0, 0, 0, 0);

    INSERT dbo.CUSTOMER_VEHICLE (VehicleNo, CustomerId)
    VALUES (LEFT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 15), @customer);
    DECLARE @vehicle int = CONVERT(int, SCOPE_IDENTITY());

    INSERT dbo.QUOTATION
        (QuoteNo, CustomerId, VehicleId, CustomerRequest, ExpiryDate, DiscountPercent, IncludeVat,
         PartsSubtotal, LabourSubtotal, DiscountAmount, VatAmount)
    VALUES (N'QT-schema-smoke', @customer, @vehicle, N'Check brakes',
            DATEADD(day, 14, SYSUTCDATETIME()), 10, 1, 200, 12.35, 21.24, 34.40);
    DECLARE @quote int = CONVERT(int, SCOPE_IDENTITY());

    IF NOT EXISTS (
        SELECT 1 FROM dbo.QUOTATION WHERE Id = @quote AND Status = N'Draft'
            AND NetSubtotal = 212.35 AND GrandTotal = 225.51 AND DATALENGTH(RowVer) = 8
    )
        THROW 51000, 'Quotation defaults or totals did not match.', 1;

    INSERT dbo.QUOTATION_ITEM (QuotationId, LineNumber, ItemType, Description, Quantity, UnitPrice)
    VALUES (@quote, 1, N'Part', N'Brake pad', 2, 100),
           (@quote, 2, N'Labour', N'Inspect brakes', 1.25, 9.88);

    IF (SELECT SUM(LineTotal) FROM dbo.QUOTATION_ITEM WHERE QuotationId = @quote) <> 212.35
        THROW 51000, 'Quotation item totals did not match.', 1;

    BEGIN TRY
        UPDATE dbo.QUOTATION SET Status = N'Other' WHERE Id = @quote;
        THROW 51000, 'Invalid status was accepted.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 547 THROW;
    END CATCH;

    BEGIN TRY
        INSERT dbo.QUOTATION_ITEM (QuotationId, LineNumber, ItemType, Description, Quantity, UnitPrice)
        VALUES (@quote, 3, N'Part', N'Wheel nut', 1.25, 8);
        THROW 51000, 'Fractional part quantity was accepted.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 547 THROW;
    END CATCH;

    BEGIN TRY
        INSERT dbo.QUOTATION_ITEM (QuotationId, LineNumber, ItemType, Description, Quantity, UnitPrice)
        VALUES (@quote, 3, N'Part', N'Brake pad', 1, 100);
        THROW 51000, 'Duplicate part was accepted.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() NOT IN (2601, 2627) THROW;
    END CATCH;

    BEGIN TRY
        UPDATE dbo.QUOTATION SET VehicleId = -1 WHERE Id = @quote;
        THROW 51000, 'Missing vehicle was accepted.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 547 THROW;
    END CATCH;

    ROLLBACK TRANSACTION;
    PRINT 'PASS: quotation defaults, totals, item constraints, and vehicle foreign key.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
