/* Option 1 (extra) - JOB_TIME_ENTRY: start/stop time per mechanic per job.
   A mechanic can have only ONE running timer at a time (filtered unique index). */
IF OBJECT_ID(N'dbo.JOB_TIME_ENTRY', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.JOB_TIME_ENTRY
    (
        Id         int IDENTITY(1,1) NOT NULL,
        JobCardId  int               NOT NULL,
        MechanicId nvarchar(450)     NOT NULL,
        StartedAt  datetime2         NOT NULL CONSTRAINT DF_JOB_TIME_ENTRY_StartedAt DEFAULT (SYSUTCDATETIME()),
        StoppedAt  datetime2         NULL,
        CONSTRAINT PK_JOB_TIME_ENTRY PRIMARY KEY (Id),
        CONSTRAINT FK_JOB_TIME_ENTRY_JOB_CARD FOREIGN KEY (JobCardId) REFERENCES dbo.JOB_CARD (Id),
        CONSTRAINT FK_JOB_TIME_ENTRY_Mechanic FOREIGN KEY (MechanicId) REFERENCES dbo.USER_ACCOUNT (Id),
        CONSTRAINT CK_JOB_TIME_ENTRY_Order CHECK (StoppedAt IS NULL OR StoppedAt >= StartedAt)
    );
    CREATE INDEX IX_JOB_TIME_ENTRY_JobCardId ON dbo.JOB_TIME_ENTRY (JobCardId);
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_JOB_TIME_ENTRY_OneOpenPerMechanic'
               AND object_id = OBJECT_ID(N'dbo.JOB_TIME_ENTRY'))
    CREATE UNIQUE INDEX UX_JOB_TIME_ENTRY_OneOpenPerMechanic
        ON dbo.JOB_TIME_ENTRY (MechanicId) WHERE StoppedAt IS NULL;
GO
