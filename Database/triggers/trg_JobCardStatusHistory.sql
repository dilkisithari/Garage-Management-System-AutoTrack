/* Option 1 (extra) - records every job card status change with user and time.
   The user name comes from SESSION_CONTEXT('ActorUsername'), which the app sets
   on every request (same approach as the Option 3 audit triggers). */
CREATE OR ALTER TRIGGER dbo.trg_JobCardStatusHistory
ON dbo.JOB_CARD
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT dbo.JOB_STATUS_HISTORY (JobCardId, OldStatus, NewStatus, ChangedBy)
    SELECT i.Id,
           d.Status,
           i.Status,
           COALESCE(CONVERT(nvarchar(256), SESSION_CONTEXT(N'ActorUsername')), ORIGINAL_LOGIN())
    FROM inserted AS i
    LEFT JOIN deleted AS d ON d.Id = i.Id
    WHERE d.Id IS NULL OR d.Status <> i.Status;
END;
GO
