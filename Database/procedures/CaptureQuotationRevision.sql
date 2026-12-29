-- A save already holds the quotation lock. Startup captures only missing baselines.
CREATE OR ALTER PROCEDURE dbo.CaptureQuotationRevision
    @QuotationId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @OwnTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @Captured table (QuotationId int PRIMARY KEY, VersionNo int NOT NULL);
    DECLARE @Actor nvarchar(256) = CASE WHEN @QuotationId IS NULL THEN N'System (initial snapshot)'
        ELSE COALESCE(CONVERT(nvarchar(256), SESSION_CONTEXT(N'ActorUsername')), ORIGINAL_LOGIN()) END;

    BEGIN TRY
        IF @OwnTransaction = 1 BEGIN TRANSACTION;

        INSERT dbo.QUOTATION_REVISION
            (QuotationId, VersionNo, SavedAt, SavedBy, CustomerId, CustomerName, CustomerEmail, CustomerPhone,
             VehicleId, VehicleNo, VehicleModel, CustomerRequest, Mileage, Notes, DiscountPercent, IncludeVat,
             PartsSubtotal, LabourSubtotal, NetSubtotal, DiscountAmount, VatAmount, GrandTotal)
        OUTPUT inserted.QuotationId, inserted.VersionNo INTO @Captured
        SELECT q.Id, ISNULL(lastVersion.VersionNo, 0) + 1, SYSUTCDATETIME(), @Actor,
               q.CustomerId, u.FullName, u.Email, u.PhoneNumber, q.VehicleId, v.VehicleNo, v.Model,
               q.CustomerRequest, q.Mileage, q.Notes, q.DiscountPercent, q.IncludeVat,
               q.PartsSubtotal, q.LabourSubtotal, q.NetSubtotal, q.DiscountAmount, q.VatAmount, q.GrandTotal
        FROM dbo.QUOTATION AS q WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN dbo.USER_ACCOUNT AS u ON u.Id = q.CustomerId
        INNER JOIN dbo.CUSTOMER_VEHICLE AS v ON v.Id = q.VehicleId
        OUTER APPLY (SELECT MAX(r.VersionNo) AS VersionNo FROM dbo.QUOTATION_REVISION AS r
                     WHERE r.QuotationId = q.Id) AS lastVersion
        WHERE q.Id = @QuotationId OR (@QuotationId IS NULL AND lastVersion.VersionNo IS NULL);

        INSERT dbo.QUOTATION_REVISION_ITEM
            (QuotationId, VersionNo, LineNumber, ItemType, Description, Quantity, UnitPrice, LineTotal)
        SELECT c.QuotationId, c.VersionNo, i.LineNumber, i.ItemType, i.Description, i.Quantity, i.UnitPrice, i.LineTotal
        FROM @Captured AS c
        INNER JOIN dbo.QUOTATION_ITEM AS i ON i.QuotationId = c.QuotationId;

        IF @OwnTransaction = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @OwnTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

EXEC dbo.CaptureQuotationRevision;
GO
