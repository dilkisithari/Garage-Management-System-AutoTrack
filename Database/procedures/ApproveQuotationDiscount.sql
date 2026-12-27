CREATE OR ALTER PROCEDURE dbo.ApproveQuotationDiscount
    @QuotationId int,
    @OwnerId nvarchar(450),
    @ExpectedRowVer binary(8)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    -- The version check and approval happen in the same atomic UPDATE.
    -- Sent is allowed for older quotations issued before this rule existed.
    UPDATE dbo.QUOTATION
    SET DiscountApprovedById = @OwnerId, DiscountApprovedAt = SYSUTCDATETIME()
    WHERE Id = @QuotationId AND RowVer = @ExpectedRowVer
      AND Status IN (N'Draft', N'Sent') AND ExpiresAt > SYSUTCDATETIME()
      AND DiscountPercent > 10 AND DiscountApprovedById IS NULL;

    IF @@ROWCOUNT = 1 RETURN;
    IF NOT EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuotationId)
        THROW 51001, 'Quotation was not found.', 1;
    IF EXISTS (SELECT 1 FROM dbo.QUOTATION WHERE Id = @QuotationId AND RowVer <> @ExpectedRowVer)
        THROW 51003, 'The quotation changed. Reload it before approving the discount.', 1;
    THROW 51002, 'Only an unexpired quotation awaiting discount approval can be approved.', 1;
END;
GO
