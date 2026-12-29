# Option 5 Quotation Database Demo

## 1. Start the demo

Use a disposable LocalDB database. The Postman collection creates accounts, a booking, quotations and a job card. The SQL workflow test also installs a temporary trigger to simulate a failure.

Open Command Prompt in the repository root. On the first run, choose a demo password with at least 12 characters, including uppercase and lowercase letters, a digit and a symbol. Enter it when prompted. The app creates the Owner account on first startup. On later runs, use the same password for that database.

```bat
set "ConnectionStrings__AutoTrack=Server=(localdb)\MSSQLLocalDB;Database=AutoTrack_QuotationTest_Demo;Trusted_Connection=True;TrustServerCertificate=True"
set "BootstrapOwner__Email=owner@example.test"
set /p "BootstrapOwner__Password=Enter the demo Owner password: "
dotnet run --launch-profile https
```

Wait for the app to listen on `https://localhost:7020`. The startup runner installs the quotation tables, procedures, trigger, views and permissions. Keep this window open.

## 2. Run the Postman collection

1. Open the Postman desktop app. Choose **Import** and select [Option5-Quotations.postman_collection.json](../Tests/Option5-Quotations.postman_collection.json).
2. Open **AutoTrack | Option 5 quotations** and select **Variables**. Set the local value of `ownerPassword` to the demo password. The defaults are `owner@example.test` and `https://localhost:7020`. If you started the demo on a different local port, update `baseUrl` without a trailing slash. Save the local values.
3. Select **Run collection**. Keep all four folders selected in order, set **Iterations** to **1**, and keep cookies enabled. Run the collection. The sign-ins and security tokens are handled automatically.
4. Open the results and expand **Accept and create a job card** and **Repeat Accept and check the same job card**. Both requests should return the same job number and ID. A complete run executes **46 requests and 74 checks**.

Owner and Front Desk can call `GET /api/quotations/prices?search=filter` to find active parts by code or name. Omit `search` to list all active parts. Each result includes `id`, `code`, `name`, `unitPrice` and the hourly `labourRate` in LKR. The rate is `null` until entered in the parts form. The collection checks the initial inventory, so restart the app before running it after a parts edit.

The collection generates unique test accounts for Front Desk and two customers. Customer One books a service to register a vehicle. Front Desk creates two estimates for that vehicle. Customer Two tries to access the first estimate. Customer One accepts the first and rejects the second. Finally, the Owner checks the job card and the audit history.

| Check | Expected result |
|---|---|
| Save with a submitted total of LKR 1 and a submitted status of Accepted | HTTP 201, Draft, LKR 225.51 calculated from the item lines |
| Edit the part price from LKR 100 to LKR 125 | HTTP 200, LKR 278.61 and a new row version |
| Reuse the previous row version | HTTP 409, stale edit rejected |
| Pair the vehicle with another customer | HTTP 400 |
| Staff attempt to accept or customer attempts to edit | HTTP 403 |
| Another customer tries to read or accept the quotation | HTTP 404 |
| Accept twice | HTTP 200 both times, same job number and ID |
| Reject the second estimate, then try to accept it | HTTP 200 with a null job link, then HTTP 409 |

The expected 400, 403, 404 and 409 responses count as passes. If the first login fails, check the demo password and the running app URL. Run the whole collection again after correcting the setup. Each run creates fresh demo records.

## 3. Show the screens

In the quotation builder, enter a part code or name and click **Look up part price**. Leave the name blank to browse active parts. For labour, enter the service description and click **Look up hourly rate** to choose a part with a configured rate. You can still enter either amount manually.

1. In a private browser window, register a customer at `/Account/Register` and sign in. Open `/Appointments/Book` and book a service with a new vehicle registration. This makes the vehicle available in the quotation builder.
2. In a separate browser session, sign in as the demo Owner. Open **Operations → Quotations → New Quotation** or visit `/FrontDesk/Quotations`. Select the customer and their vehicle. Enter **Check brakes** as the requested work.
3. Add **Brake pad**, quantity **2**, unit price **100**. Add **Fit pads**, **1.25** hours at **9.88** per hour. Set a **10%** discount and enable **18% VAT**. The preview should show **LKR 225.51**. Save the draft and compare the displayed total with the preview.
4. Edit the draft, set the part price to **125**, and save. The total should be **LKR 278.61**. Open **Revision history** to compare v1 and v2. The changed price and total are highlighted, with a difference of **LKR 53.10**. Return to the quotation and click **Send to Customer**. The quotation becomes visible in the customer's list.
5. In the customer session, open `/Quotation`. Click **View** and show the read-only estimate and the note about job creation. Click **Accept** and record the job number. Refresh the Owner's details page to show **Accepted**, the same job number and the audit trail.
6. Send a second quotation and click **Reject** as the customer. Use the staff list's **Rejected** filter to show that the second quotation has no job number.

## 4. Run the SQL tests

In a second Command Prompt, run the five test scripts from the repository root.

```bat
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationSchema.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationWorkflow.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationReporting.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationExpiry.test.sql
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -d AutoTrack_QuotationTest_Demo -I -b -i Database/tests/QuotationDiscount.test.sql
```

The workflow test leaves example rows that you can query. Its failure case throws during the part copy, after the job header insert. The quotation stays **Sent** and the new job disappears when the transaction rolls back. The reporting test rolls back its own fixtures after checking the trigger, views, and SQL role permissions.

## 5. Queries to show in SSMS

Connect to `(localdb)\MSSQLLocalDB`, select `AutoTrack_QuotationTest_Demo`, and run:

```sql
-- Join the quotation to its customer, vehicle and converted job.
SELECT TOP (10) QuoteNo, CustomerName, VehicleNo, Status, NetSubtotal,
       DiscountAmount, VatAmount, GrandTotal, ConvertedJobCardNo
FROM dbo.vw_QuotationSummary
ORDER BY Id DESC;

-- See the status, price and job-link changes captured by the trigger.
-- To inspect a specific screen result, replace this lookup with its quotation ID.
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

-- Inspect the latest forced failure from the workflow test.
SELECT TOP (1) QuoteNo, Status, ConvertedJobCardNo
FROM dbo.vw_QuotationSummary
WHERE CustomerRequest = N'Rollback job'
ORDER BY Id DESC;

-- Show the CTE, conditional aggregation, and acceptance rate.
SELECT MonthStart, QuotationCount, DraftCount, SentCount, ExpiredCount, AcceptedCount,
       RejectedCount, QuotedValue, AcceptedValue, AcceptanceRatePercent
FROM dbo.vw_QuotationMonthlyStats
ORDER BY MonthStart DESC;
```

The rollback query should show **Sent** with a null job number. The workflow test also checks that the customer has no extra job card after the failure.

### Monthly report for the Option 10 dashboard

With an Owner session, call `GET /api/quotations/reports/monthly` for the last 12 months including the current UTC month. Use `?year=2026` for January through December of a specific year. The API returns 12 rows in chronological order. A year outside 1–9999 returns HTTP 400. A signed-out caller receives 401 and other roles receive 403.

The dashboard can use `month` as the chart label. For example, a month with one accepted and one rejected quotation could look like this.

```json
{
  "month": "2026-12",
  "quotationCount": 2,
  "acceptedCount": 1,
  "rejectedCount": 1,
  "totalQuotedValue": 504.12,
  "acceptanceRatePercent": 50.00
}
```

The SQL view groups quotations by UTC creation month and uses their current status. The total quoted value in LKR sums the current grand totals of all quotations, including drafts, sent, expired and rejected quotations. Each quotation contributes once, regardless of its revision count. The acceptance rate is 100 × accepted ÷ (accepted + rejected), rounded to two decimal places. Months with no answers return a null rate. Empty months have zero counts and value.

## 6. What to point out

- **Revision history.** Each successful draft save creates one numbered snapshot. The original quotation and its items are copied into `QUOTATION_REVISION` and `QUOTATION_REVISION_ITEM` by `CaptureQuotationRevision` inside the save transaction. The composite key links each line to its exact version. Existing quotations start with a baseline at deployment. Failed edits, approval and customer decisions do not add versions. The workflow test verifies the two saved prices and totals after a failed edit.
- **Comparison.** Owner and FrontDesk can select any two saved versions. The API lists them at `GET /api/quotations/{id}/revisions` and returns one snapshot with its lines at `GET /api/quotations/{id}/revisions/{version}`. Customers have access to the issued quotation only.

- **Discount approval.** Save a draft with a 10.01% discount. FrontDesk can see that approval is pending, and Send is disabled. Sign in as Owner, open the draft and click **Approve discount**. The audit shows the Owner and approval time. Edit the draft to see the approval clear, then approve it again before sending. Exactly 10% needs no approval.
- **API and SQL enforcement.** The Owner calls `POST /api/quotations/{id}/approve-discount` with the current `rowVersion` from the quotation details as a Base64 string in the JSON body. The API takes the approver ID from the login. An unauthorized role gets HTTP 403. A stale approval or an unapproved send returns HTTP 409. The SQL procedure checks the version, and `trg_QuotationDiscountApproval` validates the active Owner and blocks direct unapproved changes to Sent or Accepted.

- **Expiry.** New quotations expire exactly 14 days after creation in UTC. Edits keep the original deadline. The procedure `dbo.ExpireQuotations` marks overdue Sent quotations as Expired at startup and when the application loads quotations or processes a customer decision. Expired quotations cannot be accepted or rejected. The expiry test simulates old records, runs the procedure twice and verifies a single audit entry. To run a sweep manually in SSMS, execute `EXEC dbo.ExpireQuotations;`.

- **Integrity.** The tables use primary and foreign keys, unique indexes, and checks. SQL Server generates the quote number with a sequence and tracks stale edits with `rowversion`.
- **Transactions.** `SaveQuotation` calculates the totals from item lines. `RespondToQuotation` and `ConvertQuotationToJobCard` commit the acceptance and job-card copy together. A lock on the quotation serializes concurrent responses.
- **Audit.** The trigger reads `inserted` and `deleted` and writes the old and new values to the shared `AUDIT_LOG`. The quotation audit view exposes those fields without granting access to the full audit table.
- **Permissions.** SQL staff roles can use the quotation views and staff procedures. The web application handles customer responses under its service connection using the signed-in Identity user ID. Direct SQL end-user roles cannot call the response or conversion procedure.
- **Pricing.** SQL rounds each line to two decimal places, applies the percentage discount, then calculates VAT on the discounted amount. The edited quotation has a subtotal of LKR 262.35, discount of LKR 26.24 and VAT of LKR 42.50. Option 1 calculates job cost from the copied part and labour lines, so its cost is LKR 262.35 for this example.
