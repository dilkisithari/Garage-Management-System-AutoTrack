/* Option 1 - CompleteJobCard (the ACID transaction)

   In ONE transaction:
     1. lock the job card and check it can be completed
     2. check stock for every part (rows are locked so nobody else can take it)
     3. set the status to Completed (trigger trg_BlockCompletionWithoutParts re-checks)
     4. deduct stock
     5. create the invoice and link it to the job card
   If ANY step fails, everything is rolled back.

   Custom error numbers (the C# code maps them):
     50001 job card not found
     50002 job card already completed
     50003 not enough stock
     50010 raised by trigger trg_BlockCompletionWithoutParts

   Stock note: STOCK is matched by PartName and the lowest Id is used when a
   name appears twice. When Option 6 delivers the PART table, change the three
   STOCK references below.

   Invoice note: the INVOICE insert (step 5) is inline for now. When Option 7
   delivers its invoice-creation procedure, call it here instead. */
CREATE OR ALTER PROCEDURE dbo.CompleteJobCard
    @JobCardId   int,
    @CompletedBy nvarchar(256) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @invoiceId int, @invoiceNo nvarchar(30), @total decimal(18,2);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. lock the job card and check its state
        DECLARE @status nvarchar(30), @jobNo nvarchar(30), @customerId nvarchar(450);

        SELECT @status = Status, @jobNo = JobNo, @customerId = CustomerId
        FROM dbo.JOB_CARD WITH (UPDLOCK, ROWLOCK)
        WHERE Id = @JobCardId;

        IF @jobNo IS NULL
            THROW 50001, N'Job card not found.', 1;
        IF @status = N'Completed'
            THROW 50002, N'This job card is already completed.', 1;

        -- 2. check stock, locking the stock rows we read
        DECLARE @shortages nvarchar(1500);

        SELECT @shortages = STRING_AGG(
                   CONVERT(nvarchar(max),
                       jp.PartName + N' (need ' + CONVERT(nvarchar(20), jp.Quantity)
                       + N', in stock ' + CONVERT(nvarchar(20), CONVERT(int, COALESCE(st.Qty, 0))) + N')'),
                   N'; ')
        FROM dbo.JOB_PART AS jp
        OUTER APPLY (SELECT TOP (1) s.Quantity AS Qty
                     FROM dbo.STOCK AS s WITH (UPDLOCK, HOLDLOCK)
                     WHERE s.PartName = jp.PartName
                     ORDER BY s.Id) AS st
        WHERE jp.JobCardId = @JobCardId
          AND COALESCE(st.Qty, 0) < jp.Quantity;

        IF @shortages IS NOT NULL
        BEGIN
            DECLARE @msg nvarchar(2000) = N'Not enough stock to complete this job: ' + @shortages;
            THROW 50003, @msg, 1;
        END

        -- 3. set the status (the trigger checks stock once more)
        UPDATE dbo.JOB_CARD
        SET Status = N'Completed',
            CompletedAt = SYSUTCDATETIME(),
            CompletedBy = @CompletedBy
        WHERE Id = @JobCardId;

        -- 4. deduct stock
        UPDATE s
        SET s.Quantity = s.Quantity - jp.Quantity,
            s.UpdatedAt = SYSUTCDATETIME()
        FROM dbo.STOCK AS s
        INNER JOIN dbo.JOB_PART AS jp
                ON jp.PartName = s.PartName AND jp.JobCardId = @JobCardId
        WHERE s.Id = (SELECT TOP (1) s2.Id FROM dbo.STOCK AS s2
                      WHERE s2.PartName = s.PartName ORDER BY s2.Id);

        -- 5. create the invoice (Option 7 owns the INVOICE table)
        SET @total =
              COALESCE((SELECT SUM(p.Quantity * p.UnitPrice) FROM dbo.JOB_PART AS p WHERE p.JobCardId = @JobCardId), 0)
            + COALESCE((SELECT SUM(l.Hours * l.Rate)         FROM dbo.JOB_LABOUR AS l WHERE l.JobCardId = @JobCardId), 0);

        SET @invoiceNo = LEFT(N'INV-' + @jobNo, 30);

        INSERT dbo.INVOICE (InvoiceNo, CustomerId, IssuedAt, TotalAmount, PaidAmount, Status)
        VALUES (@invoiceNo, @customerId, SYSUTCDATETIME(), @total, 0, N'Unpaid');

        SET @invoiceId = CONVERT(int, SCOPE_IDENTITY());

        UPDATE dbo.JOB_CARD SET InvoiceId = @invoiceId WHERE Id = @JobCardId;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @JobCardId AS JobCardId, @invoiceId AS InvoiceId, @invoiceNo AS InvoiceNo, @total AS TotalAmount;
END;
GO
