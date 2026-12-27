IF OBJECT_ID(N'dbo.QUOTATION_REVISION', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.QUOTATION_REVISION
    (
        QuotationId        int            NOT NULL,
        VersionNo          int            NOT NULL,
        SavedAt            datetime2      NOT NULL,
        SavedBy            nvarchar(256)  NOT NULL,
        CustomerId         nvarchar(450)  NOT NULL,
        CustomerName       nvarchar(max)  NOT NULL,
        CustomerEmail      nvarchar(256)  NULL,
        CustomerPhone      nvarchar(max)  NULL,
        VehicleId          int            NOT NULL,
        VehicleNo          nvarchar(15)   NOT NULL,
        VehicleModel       nvarchar(120)  NULL,
        CustomerRequest    nvarchar(500)  NOT NULL,
        Mileage            int            NULL,
        Notes              nvarchar(500)  NULL,
        DiscountPercent    decimal(5,2)   NOT NULL,
        IncludeVat         bit            NOT NULL,
        PartsSubtotal      decimal(18,2)  NOT NULL,
        LabourSubtotal     decimal(18,2)  NOT NULL,
        NetSubtotal        decimal(18,2)  NOT NULL,
        DiscountAmount     decimal(18,2)  NOT NULL,
        VatAmount          decimal(18,2)  NOT NULL,
        GrandTotal         decimal(18,2)  NOT NULL,
        CONSTRAINT PK_QUOTATION_REVISION PRIMARY KEY (QuotationId, VersionNo),
        CONSTRAINT FK_QUOTATION_REVISION_Quotation FOREIGN KEY (QuotationId) REFERENCES dbo.QUOTATION (Id),
        CONSTRAINT CK_QUOTATION_REVISION_Version CHECK (VersionNo > 0),
        CONSTRAINT CK_QUOTATION_REVISION_Discount CHECK (DiscountPercent BETWEEN 0 AND 100),
        CONSTRAINT CK_QUOTATION_REVISION_Totals CHECK (NetSubtotal = PartsSubtotal + LabourSubtotal
            AND GrandTotal = NetSubtotal - DiscountAmount + VatAmount AND GrandTotal >= 0)
    );
END;
GO
