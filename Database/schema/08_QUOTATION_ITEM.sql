IF OBJECT_ID(N'dbo.QUOTATION_ITEM', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.QUOTATION_ITEM
    (
        Id          int IDENTITY(1,1) NOT NULL,
        QuotationId int               NOT NULL,
        LineNumber  int               NOT NULL,
        ItemType    nvarchar(6)       NOT NULL,
        Description nvarchar(200)     NOT NULL,
        Quantity    decimal(12,2)     NOT NULL,
        UnitPrice   decimal(18,2)     NOT NULL,
        LineTotal   AS CONVERT(decimal(18,2), ROUND(Quantity * UnitPrice, 2)) PERSISTED,
        CONSTRAINT PK_QUOTATION_ITEM PRIMARY KEY (Id),
        CONSTRAINT FK_QUOTATION_ITEM_Quotation FOREIGN KEY (QuotationId)
            REFERENCES dbo.QUOTATION (Id) ON DELETE CASCADE,
        CONSTRAINT UQ_QUOTATION_ITEM_Line UNIQUE (QuotationId, LineNumber),
        CONSTRAINT CK_QUOTATION_ITEM_LineNumber CHECK (LineNumber > 0),
        CONSTRAINT CK_QUOTATION_ITEM_Description CHECK (LEN(TRIM(Description)) > 0),
        CONSTRAINT CK_QUOTATION_ITEM_UnitPrice CHECK (UnitPrice >= 0),
        -- Keep items within the types supported by Option 1's JOB_PART and JOB_LABOUR.
        CONSTRAINT CK_QUOTATION_ITEM_TypeAndQuantity CHECK
        (
            Quantity > 0 AND
            (
                (ItemType = N'Part' AND LEN(Description) <= 120
                    AND Quantity = FLOOR(Quantity) AND Quantity <= 2147483647)
                OR (ItemType = N'Labour' AND Quantity <= 99999.99)
            )
        )
    );

    -- JOB_PART allows one row per part name per job card.
    CREATE UNIQUE INDEX UX_QUOTATION_ITEM_Part
        ON dbo.QUOTATION_ITEM (QuotationId, Description) WHERE ItemType = N'Part';
END
GO
