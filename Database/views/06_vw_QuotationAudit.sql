CREATE OR ALTER VIEW dbo.vw_QuotationAudit
AS
SELECT audit.Id AS AuditId, audit.OccurredAt, audit.ActorUsername, audit.Action,
       TRY_CONVERT(int, JSON_VALUE(snapshot.CurrentValues, '$.Id')) AS QuotationId,
       JSON_VALUE(snapshot.CurrentValues, '$.QuoteNo') AS QuoteNo,
       JSON_VALUE(snapshot.PreviousValues, '$.Status') AS OldStatus,
       JSON_VALUE(snapshot.CurrentValues, '$.Status') AS NewStatus,
       TRY_CONVERT(decimal(18,2), JSON_VALUE(snapshot.PreviousValues, '$.GrandTotal')) AS OldGrandTotal,
       TRY_CONVERT(decimal(18,2), JSON_VALUE(snapshot.CurrentValues, '$.GrandTotal')) AS NewGrandTotal,
       TRY_CONVERT(datetime2, JSON_VALUE(snapshot.PreviousValues, '$.DiscountApprovedAt')) AS OldDiscountApprovedAt,
       TRY_CONVERT(datetime2, JSON_VALUE(snapshot.CurrentValues, '$.DiscountApprovedAt')) AS NewDiscountApprovedAt,
       TRY_CONVERT(int, JSON_VALUE(snapshot.PreviousValues, '$.ConvertedJobCardId')) AS OldJobCardId,
       TRY_CONVERT(int, JSON_VALUE(snapshot.CurrentValues, '$.ConvertedJobCardId')) AS NewJobCardId
FROM dbo.AUDIT_LOG AS audit
CROSS APPLY (VALUES
(
    CASE WHEN ISJSON(audit.OldValues) = 1 THEN audit.OldValues END,
    CASE WHEN ISJSON(audit.NewValues) = 1 THEN audit.NewValues END
)) AS snapshot (PreviousValues, CurrentValues)
WHERE audit.TableName = N'QUOTATION';
GO
