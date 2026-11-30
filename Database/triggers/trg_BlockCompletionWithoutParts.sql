/* Option 1 - blocks a job card from becoming 'Completed' when a required part
   is not available in stock.

   This is the safety net behind CompleteJobCard: even if someone runs
   UPDATE dbo.JOB_CARD SET Status = 'Completed' by hand, the update is rejected.
   A part counts as available when STOCK has a row with the same PartName and
   Quantity >= the quantity on the job card. */
CREATE OR ALTER TRIGGER dbo.trg_BlockCompletionWithoutParts
ON dbo.JOB_CARD
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(Status)
        RETURN;

    IF EXISTS
    (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d ON d.Id = i.Id
        INNER JOIN dbo.JOB_PART AS jp ON jp.JobCardId = i.Id
        WHERE i.Status = N'Completed'
          AND d.Status <> N'Completed'
          AND COALESCE((SELECT TOP (1) s.Quantity
                        FROM dbo.STOCK AS s
                        WHERE s.PartName = jp.PartName
                        ORDER BY s.Id), 0) < jp.Quantity
    )
    BEGIN
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW 50010, N'Cannot complete the job card: one or more required parts are not available in stock.', 1;
    END
END;
GO
