CREATE OR ALTER PROCEDURE dbo.ConvertQuotationToJobCard
    @QuotationId int,
    @JobCardId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @OwnTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @OwnTransaction = 1 BEGIN TRANSACTION;

        DECLARE @Status nvarchar(8);
        SET @JobCardId = NULL;
        SELECT @Status = Status, @JobCardId = ConvertedJobCardId
        FROM dbo.QUOTATION WITH (UPDLOCK, HOLDLOCK)
        WHERE Id = @QuotationId;

        IF @Status IS NULL THROW 51001, 'Quotation was not found.', 1;
        IF @Status <> N'Accepted' THROW 51002, 'Only accepted quotations can be converted.', 1;

        -- The held quotation lock serializes conversions, including retries.
        IF @JobCardId IS NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuotationId)
                THROW 51002, 'The quotation has no items to convert.', 1;

            DECLARE @Number int = NEXT VALUE FOR dbo.seq_JobCardNo;
            DECLARE @JobNo nvarchar(30) = N'JC-' + CASE WHEN @Number < 100000
                THEN RIGHT(N'00000' + CONVERT(nvarchar(10), @Number), 5)
                ELSE CONVERT(nvarchar(10), @Number) END;

            INSERT dbo.JOB_CARD
                (JobNo, VehicleNo, CustomerId, CustomerName, DateOpened, Complaint, Notes,
                 WorkDone, PartsJson, LabourJson, TotalCost, Status)
            SELECT @JobNo, v.VehicleNo, q.CustomerId, LEFT(u.FullName, 80), CONVERT(date, SYSUTCDATETIME()),
                   q.CustomerRequest, LEFT(CONCAT(N'Converted from quotation ', q.QuoteNo, N'. ', q.Notes), 500),
                   N'', N'[]', N'[]', 0, N'Pending'
            FROM dbo.QUOTATION AS q
            INNER JOIN dbo.CUSTOMER_VEHICLE AS v ON v.Id = q.VehicleId
            INNER JOIN dbo.USER_ACCOUNT AS u ON u.Id = q.CustomerId
            WHERE q.Id = @QuotationId;

            SET @JobCardId = CONVERT(int, SCOPE_IDENTITY());

            INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice)
            SELECT @JobCardId, Description, CONVERT(int, Quantity), UnitPrice
            FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuotationId AND ItemType = N'Part';

            INSERT dbo.JOB_LABOUR (JobCardId, Description, Hours, Rate)
            SELECT @JobCardId, Description, Quantity, UnitPrice
            FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuotationId AND ItemType = N'Labour';

            EXEC dbo.usp_RefreshJobCardSummary @JobCardId = @JobCardId;

            UPDATE dbo.QUOTATION SET ConvertedJobCardId = @JobCardId WHERE Id = @QuotationId;
        END;

        IF @OwnTransaction = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @OwnTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
