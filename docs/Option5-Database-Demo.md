# Option 5 Quotation Database Demo

Use a disposable LocalDB database for this demonstration. From the repository root in Command Prompt, start AutoTrack once and wait for it to listen. The existing startup runner installs the quotation tables, procedures, trigger, views, and permissions.

```bat
set "ConnectionStrings__AutoTrack=Server=(localdb)\MSSQLLocalDB;Database=AutoTrack_QuotationTest_Demo;Trusted_Connection=True;TrustServerCertificate=True"
dotnet run --launch-profile https
```

In a second Command Prompt, run the three test scripts from the repository root.

```bat
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationSchema.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationWorkflow.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationReporting.test.sql
```

The workflow test leaves example rows that you can query. Its failure case throws during the part copy, after the job header insert. The quotation stays **Sent** and the new job disappears when the transaction rolls back. The reporting test rolls back its own fixtures after checking the trigger, views, and SQL role permissions.

## Queries to show in SSMS

Connect to `(localdb)\MSSQLLocalDB`, select `AutoTrack_QuotationTest_Demo`, and run:

```sql
-- Join the quotation to its customer, vehicle and converted job.
SELECT TOP (10) QuoteNo, CustomerName, VehicleNo, Status, NetSubtotal,
       DiscountAmount, VatAmount, GrandTotal, ConvertedJobCardNo
FROM dbo.vw_QuotationSummary
ORDER BY Id DESC;

-- See the status, price and job-link changes captured by the trigger.
DECLARE @QuoteId int = (
    SELECT TOP (1) Id FROM dbo.vw_QuotationSummary
    WHERE Status = N'Accepted' ORDER BY Id DESC
);

SELECT OccurredAt, ActorUsername, Action, OldStatus, NewStatus,
       OldGrandTotal, NewGrandTotal, OldJobCardId, NewJobCardId
FROM dbo.vw_QuotationAudit
WHERE QuotationId = @QuoteId
ORDER BY AuditId;

-- Compare original item lines with the workshop rows.
SELECT ItemType, Description, Quantity, UnitPrice, LineTotal
FROM dbo.QUOTATION_ITEM
WHERE QuotationId = @QuoteId
ORDER BY LineNumber;

DECLARE @JobCardId int = (
    SELECT ConvertedJobCardId FROM dbo.vw_QuotationSummary WHERE Id = @QuoteId
);
SELECT JobNo, Status, TotalCost FROM dbo.JOB_CARD WHERE Id = @JobCardId;
SELECT PartName, Quantity, UnitPrice FROM dbo.JOB_PART WHERE JobCardId = @JobCardId;
SELECT Description, Hours, Rate FROM dbo.JOB_LABOUR WHERE JobCardId = @JobCardId;

-- Show the CTE, conditional aggregation, and acceptance rate.
SELECT MonthStart, QuotationCount, DraftCount, SentCount, AcceptedCount,
       RejectedCount, QuotedValue, AcceptedValue, AcceptanceRatePercent
FROM dbo.vw_QuotationMonthlyStats
ORDER BY MonthStart DESC;
```

The last view groups quotations by their creation month and uses the current status of each quotation. The acceptance rate is accepted divided by accepted plus rejected, expressed as a percentage. Months with no answered quotations return a null rate.

## What to point out

- **Integrity.** The tables use primary and foreign keys, unique indexes, and checks. SQL Server generates the quote number with a sequence and tracks stale edits with `rowversion`.
- **Transactions.** `SaveQuotation` calculates the totals from item lines. `RespondToQuotation` and `ConvertQuotationToJobCard` commit the acceptance and job-card copy together. A lock on the quotation serializes concurrent responses.
- **Audit.** The trigger reads `inserted` and `deleted` and writes the old and new values to the shared `AUDIT_LOG`. The quotation audit view exposes those fields without granting access to the full audit table.
- **Permissions.** SQL staff roles can use the quotation views and staff procedures. The web application handles customer responses under its service connection using the signed-in Identity user ID. Direct SQL end-user roles cannot call the response or conversion procedure.
