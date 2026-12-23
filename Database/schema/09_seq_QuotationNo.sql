IF OBJECT_ID(N'dbo.seq_QuotationNo', N'SO') IS NULL
    CREATE SEQUENCE dbo.seq_QuotationNo AS int START WITH 1 INCREMENT BY 1;
GO
