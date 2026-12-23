-- The web application supplies @CustomerId from the signed-in user's Identity claim.
CREATE OR ALTER PROCEDURE dbo.RespondToQuotation
    @QuotationId int,
    @CustomerId nvarchar(450),
    @Accept bit
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @OwnTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @OwnTransaction = 1 BEGIN TRANSACTION;

        DECLARE @Status nvarchar(8), @ExpiryDate date, @JobCardId int, @JobNo nvarchar(30);
        SELECT @Status = Status, @ExpiryDate = ExpiryDate
        FROM dbo.QUOTATION WITH (UPDLOCK, HOLDLOCK)
        WHERE Id = @QuotationId AND CustomerId = @CustomerId AND Status <> N'Draft';

        IF @Status IS NULL THROW 51001, 'Quotation was not found.', 1;
        IF @Accept IS NULL THROW 51005, 'Choose Accept or Reject.', 1;

        DECLARE @Decision nvarchar(8) = CASE WHEN @Accept = 1 THEN N'Accepted' ELSE N'Rejected' END;
        IF @Status <> @Decision
        BEGIN
            IF @Status <> N'Sent' THROW 51002, 'This quotation has already been answered.', 1;
            IF @Accept = 1 AND @ExpiryDate < CONVERT(date, SYSUTCDATETIME())
                THROW 51002, 'This quotation has expired.', 1;

            UPDATE dbo.QUOTATION SET Status = @Decision WHERE Id = @QuotationId;
        END;

        IF @Accept = 1
        BEGIN
            EXEC dbo.ConvertQuotationToJobCard @QuotationId, @JobCardId OUTPUT;
            SELECT @JobNo = JobNo FROM dbo.JOB_CARD WHERE Id = @JobCardId;
        END;

        IF @OwnTransaction = 1 COMMIT TRANSACTION;
        SELECT @QuotationId AS Id, @Decision AS Status, @JobCardId AS JobCardId, @JobNo AS JobNo;
    END TRY
    BEGIN CATCH
        IF @OwnTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
