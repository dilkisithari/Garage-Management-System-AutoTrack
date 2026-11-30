/* Option 1 (extra) - JOB_STATUS_HISTORY: every status change, who and when.
   Filled by trigger trg_JobCardStatusHistory. */
IF OBJECT_ID(N'dbo.JOB_STATUS_HISTORY', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.JOB_STATUS_HISTORY
    (
        Id         bigint IDENTITY(1,1) NOT NULL,
        JobCardId  int                  NOT NULL,
        OldStatus  nvarchar(30)         NULL,
        NewStatus  nvarchar(30)         NOT NULL,
        ChangedBy  nvarchar(256)        NOT NULL,
        ChangedAt  datetime2            NOT NULL CONSTRAINT DF_JOB_STATUS_HISTORY_ChangedAt DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT PK_JOB_STATUS_HISTORY PRIMARY KEY (Id),
        CONSTRAINT FK_JOB_STATUS_HISTORY_JOB_CARD FOREIGN KEY (JobCardId)
            REFERENCES dbo.JOB_CARD (Id)
    );
    CREATE INDEX IX_JOB_STATUS_HISTORY_JobCardId ON dbo.JOB_STATUS_HISTORY (JobCardId, ChangedAt);
END
GO
