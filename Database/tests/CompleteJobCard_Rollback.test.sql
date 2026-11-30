/* Option 1 - transaction tests for dbo.CompleteJobCard
   Run in SSMS / Azure Data Studio against the AutoTrack database.
   Each test prints PASS or FAIL. The script cleans up after itself.

   Test 1  success         status Completed, stock deducted, invoice created
   Test 2  stock too low   error 50003, NOTHING changed
   Test 3  late failure    stock is deducted, THEN the invoice insert fails
                           (duplicate invoice number) - the stock deduction and
                           the status change must be rolled back too
   Test 4  second attempt  completing a completed job is rejected              */
SET NOCOUNT ON;

DECLARE @p1 nvarchar(120) = N'ZZ-TEST part A';
DECLARE @p2 nvarchar(120) = N'ZZ-TEST part B';

-- ---------- clean any leftovers from an earlier run ----------
UPDATE dbo.JOB_CARD SET InvoiceId = NULL WHERE JobNo LIKE N'ZZT-%';
DELETE FROM dbo.JOB_STATUS_HISTORY WHERE JobCardId IN (SELECT Id FROM dbo.JOB_CARD WHERE JobNo LIKE N'ZZT-%');
DELETE FROM dbo.JOB_CARD WHERE JobNo LIKE N'ZZT-%';
DELETE FROM dbo.INVOICE WHERE InvoiceNo LIKE N'INV-ZZT-%';
DELETE FROM dbo.STOCK WHERE PartName IN (@p1, @p2);

-- ---------- test data (committed, removed at the end) ----------
INSERT dbo.STOCK (PartName, Quantity, UnitPrice, UpdatedAt) VALUES (@p1, 10, 100, SYSUTCDATETIME());
INSERT dbo.STOCK (PartName, Quantity, UnitPrice, UpdatedAt) VALUES (@p2, 1,  250, SYSUTCDATETIME());

DECLARE @ok int, @j1 int, @j2 int, @j3 int, @err int, @qty decimal(18,2), @status nvarchar(30), @n int;

INSERT dbo.JOB_CARD (JobNo, VehicleNo, DateOpened, Complaint, WorkDone, PartsJson, LabourJson, TotalCost, Status)
VALUES (N'ZZT-1', N'ZZ-0001', SYSUTCDATETIME(), N'test 1', N'', N'[]', N'[]', 0, N'In Progress');
SET @j1 = CONVERT(int, SCOPE_IDENTITY());
INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@j1, @p1, 3, 100);
INSERT dbo.JOB_LABOUR (JobCardId, Description, Hours, Rate) VALUES (@j1, N'test labour', 2, 50);

INSERT dbo.JOB_CARD (JobNo, VehicleNo, DateOpened, Complaint, WorkDone, PartsJson, LabourJson, TotalCost, Status)
VALUES (N'ZZT-2', N'ZZ-0002', SYSUTCDATETIME(), N'test 2', N'', N'[]', N'[]', 0, N'In Progress');
SET @j2 = CONVERT(int, SCOPE_IDENTITY());
INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@j2, @p1, 2, 100);
INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@j2, @p2, 5, 250);   -- only 1 in stock

INSERT dbo.JOB_CARD (JobNo, VehicleNo, DateOpened, Complaint, WorkDone, PartsJson, LabourJson, TotalCost, Status)
VALUES (N'ZZT-3', N'ZZ-0003', SYSUTCDATETIME(), N'test 3', N'', N'[]', N'[]', 0, N'In Progress');
SET @j3 = CONVERT(int, SCOPE_IDENTITY());
INSERT dbo.JOB_PART (JobCardId, PartName, Quantity, UnitPrice) VALUES (@j3, @p1, 4, 100);
-- a clashing invoice number makes step 5 (invoice insert) fail AFTER stock was deducted
INSERT dbo.INVOICE (InvoiceNo, CustomerId, IssuedAt, TotalAmount, PaidAmount, Status)
VALUES (N'INV-ZZT-3', NULL, SYSUTCDATETIME(), 0, 0, N'Unpaid');

-- ---------- Test 1: success ----------
EXEC dbo.CompleteJobCard @JobCardId = @j1, @CompletedBy = N'sql-test';
SELECT @status = Status FROM dbo.JOB_CARD WHERE Id = @j1;
SELECT @qty = Quantity FROM dbo.STOCK WHERE PartName = @p1;
SELECT @n = COUNT(*) FROM dbo.INVOICE WHERE InvoiceNo = N'INV-ZZT-1' AND TotalAmount = 400;   -- 3x100 + 2x50
PRINT CASE WHEN @status = N'Completed' AND @qty = 7 AND @n = 1
           THEN N'PASS  test 1: completed, stock 10 -> 7, invoice total 400'
           ELSE N'FAIL  test 1' END;

-- ---------- Test 2: stock too low -> full rollback ----------
SET @err = 0;
BEGIN TRY
    EXEC dbo.CompleteJobCard @JobCardId = @j2, @CompletedBy = N'sql-test';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
END CATCH;
SELECT @status = Status FROM dbo.JOB_CARD WHERE Id = @j2;
SELECT @qty = Quantity FROM dbo.STOCK WHERE PartName = @p1;
SELECT @n = COUNT(*) FROM dbo.INVOICE WHERE InvoiceNo = N'INV-ZZT-2';
PRINT CASE WHEN @err = 50003 AND @status = N'In Progress' AND @qty = 7 AND @n = 0
           THEN N'PASS  test 2: error 50003, status unchanged, stock unchanged, no invoice'
           ELSE N'FAIL  test 2 (error ' + CONVERT(nvarchar(20), @err) + N')' END;

-- ---------- Test 3: failure AFTER the stock deduction -> full rollback ----------
SET @err = 0;
BEGIN TRY
    EXEC dbo.CompleteJobCard @JobCardId = @j3, @CompletedBy = N'sql-test';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
END CATCH;
SELECT @status = Status FROM dbo.JOB_CARD WHERE Id = @j3;
SELECT @qty = Quantity FROM dbo.STOCK WHERE PartName = @p1;
PRINT CASE WHEN @err IN (2601, 2627) AND @status = N'In Progress' AND @qty = 7
           THEN N'PASS  test 3: invoice insert failed, status and stock rolled back (stock still 7)'
           ELSE N'FAIL  test 3 (error ' + CONVERT(nvarchar(20), @err) + N', status ' + @status + N', stock ' + CONVERT(nvarchar(20), @qty) + N')' END;

-- ---------- Test 4: already completed ----------
SET @err = 0;
BEGIN TRY
    EXEC dbo.CompleteJobCard @JobCardId = @j1, @CompletedBy = N'sql-test';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
END CATCH;
PRINT CASE WHEN @err = 50002 THEN N'PASS  test 4: second completion rejected (50002)'
           ELSE N'FAIL  test 4' END;

-- ---------- clean up ----------
UPDATE dbo.JOB_CARD SET InvoiceId = NULL WHERE JobNo LIKE N'ZZT-%';
DELETE FROM dbo.JOB_STATUS_HISTORY WHERE JobCardId IN (SELECT Id FROM dbo.JOB_CARD WHERE JobNo LIKE N'ZZT-%');
DELETE FROM dbo.JOB_CARD WHERE JobNo LIKE N'ZZT-%';
DELETE FROM dbo.INVOICE WHERE InvoiceNo LIKE N'INV-ZZT-%';
DELETE FROM dbo.STOCK WHERE PartName IN (@p1, @p2);
GO
