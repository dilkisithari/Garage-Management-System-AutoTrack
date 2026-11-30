/* Option 1 - JOB_TASK: the checklist of work on a job card */
IF OBJECT_ID(N'dbo.JOB_TASK', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.JOB_TASK
    (
        Id          int IDENTITY(1,1) NOT NULL,
        JobCardId   int               NOT NULL,
        Description nvarchar(200)     NOT NULL,
        IsDone      bit               NOT NULL CONSTRAINT DF_JOB_TASK_IsDone DEFAULT (0),
        SortOrder   int               NOT NULL CONSTRAINT DF_JOB_TASK_SortOrder DEFAULT (0),
        CONSTRAINT PK_JOB_TASK PRIMARY KEY (Id),
        CONSTRAINT FK_JOB_TASK_JOB_CARD FOREIGN KEY (JobCardId)
            REFERENCES dbo.JOB_CARD (Id) ON DELETE CASCADE,
        CONSTRAINT CK_JOB_TASK_Description CHECK (LEN(LTRIM(RTRIM(Description))) > 0)
    );
    CREATE INDEX IX_JOB_TASK_JobCardId ON dbo.JOB_TASK (JobCardId);
END
GO
