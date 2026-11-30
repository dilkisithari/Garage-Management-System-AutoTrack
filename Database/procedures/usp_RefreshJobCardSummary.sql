/* Option 1 - keeps the summary columns on JOB_CARD (WorkDone, PartsJson,
   LabourJson, TotalCost) in step with JOB_TASK / JOB_PART / JOB_LABOUR.

   Why: Option 3's service history reads those summary columns, so they must
   always match the real line tables. The app calls this after every change
   to a job card's tasks, parts or labour, in the same transaction. */
CREATE OR ALTER PROCEDURE dbo.usp_RefreshJobCardSummary
    @JobCardId int
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @workDone  nvarchar(max) =
        (SELECT STRING_AGG(CONVERT(nvarchar(max), t.Description), CHAR(10))
                WITHIN GROUP (ORDER BY t.SortOrder, t.Id)
         FROM dbo.JOB_TASK AS t
         WHERE t.JobCardId = @JobCardId AND t.IsDone = 1);

    DECLARE @partsJson nvarchar(max) =
        (SELECT p.PartName, p.Quantity, p.UnitPrice
         FROM dbo.JOB_PART AS p
         WHERE p.JobCardId = @JobCardId
         ORDER BY p.Id
         FOR JSON PATH);

    DECLARE @labourJson nvarchar(max) =
        (SELECT l.Description, l.Hours, l.Rate
         FROM dbo.JOB_LABOUR AS l
         WHERE l.JobCardId = @JobCardId
         ORDER BY l.Id
         FOR JSON PATH);

    DECLARE @total decimal(18,2) =
          COALESCE((SELECT SUM(p.Quantity * p.UnitPrice) FROM dbo.JOB_PART AS p WHERE p.JobCardId = @JobCardId), 0)
        + COALESCE((SELECT SUM(l.Hours * l.Rate)         FROM dbo.JOB_LABOUR AS l WHERE l.JobCardId = @JobCardId), 0);

    UPDATE dbo.JOB_CARD
    SET WorkDone   = LEFT(COALESCE(@workDone, N''), 2000),
        PartsJson  = COALESCE(@partsJson, N'[]'),
        LabourJson = COALESCE(@labourJson, N'[]'),
        TotalCost  = @total
    WHERE Id = @JobCardId;
END;
GO
