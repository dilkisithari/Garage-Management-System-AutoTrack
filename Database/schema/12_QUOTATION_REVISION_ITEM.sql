IF OBJECT_ID(N'dbo.QUOTATION_REVISION_ITEM', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.QUOTATION_REVISION_ITEM
    (
        QuotationId int            NOT NULL,
        VersionNo   int            NOT NULL,
        LineNumber  int            NOT NULL,
        ItemType    nvarchar(6)    NOT NULL,
        Description nvarchar(200)  NOT NULL,
        Quantity    decimal(12,2)  NOT NULL,
        UnitPrice   decimal(18,2)  NOT NULL,
        LineTotal   decimal(18,2)  NOT NULL,
        CONSTRAINT PK_QUOTATION_REVISION_ITEM PRIMARY KEY (QuotationId, VersionNo, LineNumber),
        CONSTRAINT FK_QUOTATION_REVISION_ITEM_Revision FOREIGN KEY (QuotationId, VersionNo)
            REFERENCES dbo.QUOTATION_REVISION (QuotationId, VersionNo),
        CONSTRAINT CK_QUOTATION_REVISION_ITEM_Line CHECK (LineNumber > 0 AND ItemType IN (N'Part', N'Labour')
            AND Quantity > 0 AND UnitPrice >= 0 AND LineTotal = ROUND(Quantity * UnitPrice, 2))
    );
END;
GO
