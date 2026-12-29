CREATE OR ALTER PROCEDURE dbo.SaveQuotation
    @CustomerId nvarchar(450),
    @VehicleId int,
    @CustomerRequest nvarchar(500),
    @Mileage int,
    @Notes nvarchar(500),
    @ExpiryDate date = NULL, -- Compatibility with existing callers. SQL sets the deadline.
    @DiscountPercent decimal(5,2),
    @IncludeVat bit,
    @Items dbo.QuotationItemInput READONLY,
    @QuotationId int = NULL,
    @ExpectedRowVer binary(8) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @OwnTransaction bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @OwnTransaction = 1 BEGIN TRANSACTION;

        IF @QuotationId IS NOT NULL
        BEGIN
            DECLARE @Status nvarchar(8), @RowVer binary(8);
            SELECT @Status = Status, @RowVer = RowVer
            FROM dbo.QUOTATION WITH (UPDLOCK, HOLDLOCK)
            WHERE Id = @QuotationId;

            IF @Status IS NULL THROW 51001, 'Quotation was not found.', 1;
            IF @Status <> N'Draft' THROW 51002, 'Only draft quotations can be edited.', 1;
            IF @ExpectedRowVer IS NULL OR @RowVer <> @ExpectedRowVer
                THROW 51003, 'The draft changed. Reload it before saving.', 1;
        END;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.CUSTOMER_VEHICLE AS v WITH (HOLDLOCK)
            INNER JOIN dbo.USER_ACCOUNT AS u WITH (HOLDLOCK) ON u.Id = v.CustomerId
            INNER JOIN dbo.AspNetUserRoles AS ur WITH (HOLDLOCK) ON ur.UserId = u.Id
            INNER JOIN dbo.AspNetRoles AS r ON r.Id = ur.RoleId
            WHERE v.Id = @VehicleId AND u.Id = @CustomerId
                AND u.IsActive = 1 AND r.NormalizedName = N'CUSTOMER'
        )
            THROW 51004, 'Select a vehicle belonging to an active customer.', 1;

        DECLARE @PartsSubtotal decimal(18,2), @LabourSubtotal decimal(18,2);
        SELECT @PartsSubtotal = COALESCE(SUM(CASE WHEN ItemType = N'Part'
                   THEN ROUND(Quantity * UnitPrice, 2) ELSE 0 END), 0),
               @LabourSubtotal = COALESCE(SUM(CASE WHEN ItemType = N'Labour'
                   THEN ROUND(Quantity * UnitPrice, 2) ELSE 0 END), 0)
        FROM @Items;

        DECLARE @Subtotal decimal(18,2) = @PartsSubtotal + @LabourSubtotal;
        DECLARE @Discount decimal(18,2) = ROUND(@Subtotal * @DiscountPercent * 0.01, 2);
        DECLARE @Vat decimal(18,2) = CASE WHEN @IncludeVat = 1
            THEN ROUND((@Subtotal - @Discount) * 0.18, 2) ELSE 0 END;

        IF @QuotationId IS NULL
        BEGIN
            DECLARE @CreatedAt datetime2 = SYSUTCDATETIME();
            SET @ExpiryDate = CONVERT(date, DATEADD(day, 14, @CreatedAt));
            DECLARE @Number int = NEXT VALUE FOR dbo.seq_QuotationNo;
            DECLARE @QuoteNo nvarchar(30) = N'QT-' + CASE WHEN @Number < 100000
                THEN RIGHT(N'00000' + CONVERT(nvarchar(10), @Number), 5)
                ELSE CONVERT(nvarchar(10), @Number) END;

            INSERT dbo.QUOTATION
                (QuoteNo, CustomerId, VehicleId, CustomerRequest, Mileage, Notes, CreatedAt, ExpiryDate, DiscountPercent,
                 IncludeVat, PartsSubtotal, LabourSubtotal, DiscountAmount, VatAmount)
            VALUES (@QuoteNo, @CustomerId, @VehicleId, TRIM(@CustomerRequest), @Mileage, @Notes, @CreatedAt, @ExpiryDate,
                    @DiscountPercent, @IncludeVat, @PartsSubtotal, @LabourSubtotal, @Discount, @Vat);
            SET @QuotationId = CONVERT(int, SCOPE_IDENTITY());
        END
        ELSE
        BEGIN
            UPDATE dbo.QUOTATION
            SET CustomerId = @CustomerId, VehicleId = @VehicleId, CustomerRequest = TRIM(@CustomerRequest),
                Mileage = @Mileage, Notes = @Notes, DiscountPercent = @DiscountPercent,
                DiscountApprovedById = NULL, DiscountApprovedAt = NULL,
                IncludeVat = @IncludeVat, PartsSubtotal = @PartsSubtotal, LabourSubtotal = @LabourSubtotal,
                DiscountAmount = @Discount, VatAmount = @Vat
            WHERE Id = @QuotationId;

            DELETE FROM dbo.QUOTATION_ITEM WHERE QuotationId = @QuotationId;
        END;

        INSERT dbo.QUOTATION_ITEM (QuotationId, LineNumber, ItemType, Description, Quantity, UnitPrice)
        SELECT @QuotationId, LineNumber, ItemType, TRIM(Description), Quantity, UnitPrice
        FROM @Items;

        EXEC dbo.CaptureQuotationRevision @QuotationId = @QuotationId;

        IF @OwnTransaction = 1 COMMIT TRANSACTION;
        SELECT @QuotationId AS Id;
    END TRY
    BEGIN CATCH
        IF @OwnTransaction = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
