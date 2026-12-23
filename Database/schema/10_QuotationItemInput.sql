IF TYPE_ID(N'dbo.QuotationItemInput') IS NULL
BEGIN
    CREATE TYPE dbo.QuotationItemInput AS TABLE
    (
        LineNumber  int           NOT NULL PRIMARY KEY,
        ItemType    nvarchar(6)   NOT NULL,
        Description nvarchar(200) NOT NULL,
        Quantity    decimal(12,2) NOT NULL,
        UnitPrice   decimal(18,2) NOT NULL
    );
END
GO
