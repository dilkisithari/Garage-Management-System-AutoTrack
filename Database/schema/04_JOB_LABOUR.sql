/* Option 1 - JOB_LABOUR: labour lines (hours x rate) on a job card */
IF OBJECT_ID(N'dbo.JOB_LABOUR', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.JOB_LABOUR
    (
        Id          int IDENTITY(1,1) NOT NULL,
        JobCardId   int               NOT NULL,
        Description nvarchar(200)     NOT NULL,
        Hours       decimal(7,2)      NOT NULL,
        Rate        decimal(18,2)     NOT NULL,
        CONSTRAINT PK_JOB_LABOUR PRIMARY KEY (Id),
        CONSTRAINT FK_JOB_LABOUR_JOB_CARD FOREIGN KEY (JobCardId)
            REFERENCES dbo.JOB_CARD (Id) ON DELETE CASCADE,
        CONSTRAINT CK_JOB_LABOUR_Hours CHECK (Hours > 0),
        CONSTRAINT CK_JOB_LABOUR_Rate CHECK (Rate >= 0),
        CONSTRAINT CK_JOB_LABOUR_Description CHECK (LEN(LTRIM(RTRIM(Description))) > 0)
    );
    CREATE INDEX IX_JOB_LABOUR_JobCardId ON dbo.JOB_LABOUR (JobCardId);
END
GO
