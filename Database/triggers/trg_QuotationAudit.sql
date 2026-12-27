CREATE OR ALTER TRIGGER dbo.trg_QuotationAudit
ON dbo.QUOTATION
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- One audit row per affected quotation, including multi-row statements.
    INSERT dbo.AUDIT_LOG (ActorUsername, Action, TableName, OccurredAt, OldValues, NewValues)
    SELECT COALESCE(CONVERT(nvarchar(256), SESSION_CONTEXT(N'ActorUsername')), ORIGINAL_LOGIN()),
           CASE WHEN previous.Id IS NULL THEN N'INSERT' ELSE N'UPDATE' END,
           N'QUOTATION',
           SYSUTCDATETIME(),
           CASE WHEN previous.Id IS NOT NULL THEN
               (SELECT previous.Id, previous.QuoteNo, previous.Status, previous.GrandTotal,
                       previous.DiscountPercent, previous.DiscountApprovedAt, previous.DiscountApprovedById,
                       previous.ConvertedJobCardId
                FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER)
           END,
           (SELECT currentQuote.Id, currentQuote.QuoteNo, currentQuote.Status, currentQuote.GrandTotal,
                   currentQuote.DiscountPercent, currentQuote.DiscountApprovedAt, currentQuote.DiscountApprovedById,
                   currentQuote.ConvertedJobCardId
            FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER)
    FROM inserted AS currentQuote
    LEFT JOIN deleted AS previous ON previous.Id = currentQuote.Id
    WHERE previous.Id IS NULL
        OR previous.Status <> currentQuote.Status
        OR previous.GrandTotal <> currentQuote.GrandTotal
        OR previous.DiscountPercent <> currentQuote.DiscountPercent
        OR ISNULL(previous.DiscountApprovedById, N'') <> ISNULL(currentQuote.DiscountApprovedById, N'')
        OR ISNULL(previous.ConvertedJobCardId, 0) <> ISNULL(currentQuote.ConvertedJobCardId, 0);
END;
GO
