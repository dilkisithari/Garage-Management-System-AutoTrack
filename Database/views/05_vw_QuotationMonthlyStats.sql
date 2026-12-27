CREATE OR ALTER VIEW dbo.vw_QuotationMonthlyStats
AS
WITH Monthly AS
(
    SELECT DATEFROMPARTS(YEAR(CreatedAt), MONTH(CreatedAt), 1) AS MonthStart,
           COUNT_BIG(*) AS QuotationCount,
           SUM(CONVERT(bigint, CASE WHEN Status = N'Draft' THEN 1 ELSE 0 END)) AS DraftCount,
           SUM(CONVERT(bigint, CASE WHEN Status = N'Sent' THEN 1 ELSE 0 END)) AS SentCount,
           SUM(CONVERT(bigint, CASE WHEN Status = N'Expired' THEN 1 ELSE 0 END)) AS ExpiredCount,
           SUM(CONVERT(bigint, CASE WHEN Status = N'Accepted' THEN 1 ELSE 0 END)) AS AcceptedCount,
           SUM(CONVERT(bigint, CASE WHEN Status = N'Rejected' THEN 1 ELSE 0 END)) AS RejectedCount,
           SUM(GrandTotal) AS QuotedValue,
           SUM(CASE WHEN Status = N'Accepted' THEN GrandTotal ELSE 0 END) AS AcceptedValue
    FROM dbo.QUOTATION
    GROUP BY DATEFROMPARTS(YEAR(CreatedAt), MONTH(CreatedAt), 1)
)
SELECT MonthStart, QuotationCount, DraftCount, SentCount, ExpiredCount, AcceptedCount, RejectedCount,
       QuotedValue, AcceptedValue,
       -- Rate among quotations already answered, grouped by their creation month.
       CONVERT(decimal(5,2), 100.0 * AcceptedCount / NULLIF(AcceptedCount + RejectedCount, 0)) AS AcceptanceRatePercent
FROM Monthly;
GO
