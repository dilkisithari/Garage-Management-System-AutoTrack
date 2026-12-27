IF OBJECT_ID(N'dbo.QUOTATION', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.QUOTATION
    (
        Id                 int IDENTITY(1,1) NOT NULL,
        QuoteNo            nvarchar(30)      NOT NULL,
        CustomerId         nvarchar(450)     NOT NULL,
        VehicleId          int               NOT NULL,
        CustomerRequest    nvarchar(500)     NOT NULL,
        Mileage            int               NULL,
        Notes              nvarchar(500)     NULL,
        Status             nvarchar(8)       NOT NULL CONSTRAINT DF_QUOTATION_Status DEFAULT (N'Draft'),
        CreatedAt          datetime2         NOT NULL CONSTRAINT DF_QUOTATION_CreatedAt DEFAULT (SYSUTCDATETIME()),
        ExpiryDate         date              NOT NULL,
        DiscountPercent    decimal(5,2)      NOT NULL,
        IncludeVat         bit               NOT NULL,
        PartsSubtotal      decimal(18,2)     NOT NULL,
        LabourSubtotal     decimal(18,2)     NOT NULL,
        DiscountAmount     decimal(18,2)     NOT NULL,
        VatAmount          decimal(18,2)     NOT NULL,
        NetSubtotal        AS CONVERT(decimal(18,2), PartsSubtotal + LabourSubtotal) PERSISTED,
        GrandTotal         AS CONVERT(decimal(18,2), PartsSubtotal + LabourSubtotal - DiscountAmount + VatAmount) PERSISTED,
        ConvertedJobCardId int               NULL,
        RowVer             rowversion        NOT NULL,
        CONSTRAINT PK_QUOTATION PRIMARY KEY (Id),
        CONSTRAINT UQ_QUOTATION_QuoteNo UNIQUE (QuoteNo),
        CONSTRAINT FK_QUOTATION_Customer FOREIGN KEY (CustomerId) REFERENCES dbo.USER_ACCOUNT (Id),
        CONSTRAINT FK_QUOTATION_Vehicle FOREIGN KEY (VehicleId) REFERENCES dbo.CUSTOMER_VEHICLE (Id),
        CONSTRAINT FK_QUOTATION_JobCard FOREIGN KEY (ConvertedJobCardId) REFERENCES dbo.JOB_CARD (Id),
        CONSTRAINT CK_QUOTATION_Status CHECK (Status IN (N'Draft', N'Sent', N'Accepted', N'Rejected', N'Expired')),
        CONSTRAINT CK_QUOTATION_Conversion CHECK (ConvertedJobCardId IS NULL OR Status = N'Accepted'),
        CONSTRAINT CK_QUOTATION_Request CHECK (LEN(TRIM(CustomerRequest)) > 0),
        CONSTRAINT CK_QUOTATION_Mileage CHECK (Mileage IS NULL OR Mileage >= 0),
        CONSTRAINT CK_QUOTATION_Expiry CHECK (ExpiryDate >= CONVERT(date, CreatedAt)),
        CONSTRAINT CK_QUOTATION_Totals CHECK
        (
            PartsSubtotal >= 0 AND LabourSubtotal >= 0
            AND DiscountPercent BETWEEN 0 AND 100
            AND DiscountAmount = ROUND((PartsSubtotal + LabourSubtotal) * DiscountPercent * 0.01, 2)
            AND VatAmount = CASE WHEN IncludeVat = 1
                THEN ROUND((PartsSubtotal + LabourSubtotal - DiscountAmount) * 0.18, 2)
                ELSE 0 END
        )
    );

    CREATE UNIQUE INDEX UX_QUOTATION_ConvertedJobCard
        ON dbo.QUOTATION (ConvertedJobCardId) WHERE ConvertedJobCardId IS NOT NULL;

    CREATE INDEX IX_QUOTATION_Customer_CreatedAt ON dbo.QUOTATION (CustomerId, CreatedAt DESC);
    CREATE INDEX IX_QUOTATION_Status_CreatedAt ON dbo.QUOTATION (Status, CreatedAt DESC);
END
GO

-- Upgrade installations created before Expired was a valid status.
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE parent_object_id = OBJECT_ID(N'dbo.QUOTATION')
             AND name = N'CK_QUOTATION_Status' AND definition NOT LIKE N'%Expired%')
BEGIN
    BEGIN TRANSACTION;
    ALTER TABLE dbo.QUOTATION DROP CONSTRAINT CK_QUOTATION_Status;
    ALTER TABLE dbo.QUOTATION WITH CHECK ADD CONSTRAINT CK_QUOTATION_Status
        CHECK (Status IN (N'Draft', N'Sent', N'Accepted', N'Rejected', N'Expired'));
    COMMIT TRANSACTION;
END
GO

-- Preserve earlier deadlines promised by the old date picker. New quotes use exactly 14 days.
IF COL_LENGTH(N'dbo.QUOTATION', N'ExpiresAt') IS NULL
    ALTER TABLE dbo.QUOTATION ADD ExpiresAt AS
        (CASE WHEN ExpiryDate < CONVERT(date, DATEADD(day, 14, CreatedAt))
              THEN DATEADD(day, 1, CONVERT(datetime2, ExpiryDate))
              ELSE DATEADD(day, 14, CreatedAt) END) PERSISTED;
GO

IF COL_LENGTH(N'dbo.QUOTATION', N'DiscountApprovedById') IS NULL
    ALTER TABLE dbo.QUOTATION ADD DiscountApprovedById nvarchar(450) NULL
        CONSTRAINT FK_QUOTATION_DiscountOwner REFERENCES dbo.USER_ACCOUNT (Id),
        DiscountApprovedAt datetime2 NULL;
GO
