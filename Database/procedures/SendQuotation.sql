CREATE OR ALTER PROCEDURE dbo.SendQuotation
    @QuotationId int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @OwnTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @OwnTransaction = 1 BEGIN TRANSACTION;

        -- Lock the draft before checking its items, in the same order as SaveQuotation.
        DECLARE @Status nvarchar(8), @ExpiresAt datetime2, @Discount decimal(5,2), @ApprovedAt datetime2;
        SELECT @Status = Status, @ExpiresAt = ExpiresAt, @Discount = DiscountPercent, @ApprovedAt = DiscountApprovedAt
        FROM dbo.QUOTATION WITH (UPDLOCK, HOLDLOCK)
        WHERE Id = @QuotationId;

        IF @Status IS NULL THROW 51001, 'Quotation was not found.', 1;
        IF @Status <> N'Draft' OR @ExpiresAt <= SYSUTCDATETIME()
            OR NOT EXISTS (SELECT 1 FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuotationId)
            THROW 51002, 'Only unexpired drafts with at least one item can be sent.', 1;
        IF @Discount > 10 AND @ApprovedAt IS NULL
            THROW 51002, 'Discounts above 10% require Owner approval before sending.', 1;

        UPDATE dbo.QUOTATION SET Status = N'Sent' WHERE Id = @QuotationId;

        IF @OwnTransaction = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @OwnTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
