/* Option 1 - JOB_PART: parts used on a job card.
   PartName matches STOCK.PartName today. When Option 6 delivers the PART
   table, add a PartId column here and switch the join. */
IF OBJECT_ID(N'dbo.JOB_PART', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.JOB_PART
    (
        Id        int IDENTITY(1,1) NOT NULL,
        JobCardId int               NOT NULL,
        PartName  nvarchar(120)     NOT NULL,
        Quantity  int               NOT NULL,
        UnitPrice decimal(18,2)     NOT NULL,
        CONSTRAINT PK_JOB_PART PRIMARY KEY (Id),
        CONSTRAINT FK_JOB_PART_JOB_CARD FOREIGN KEY (JobCardId)
            REFERENCES dbo.JOB_CARD (Id) ON DELETE CASCADE,
        CONSTRAINT UQ_JOB_PART_Job_Part UNIQUE (JobCardId, PartName),
        CONSTRAINT CK_JOB_PART_Quantity CHECK (Quantity > 0),
        CONSTRAINT CK_JOB_PART_UnitPrice CHECK (UnitPrice >= 0),
        CONSTRAINT CK_JOB_PART_PartName CHECK (LEN(LTRIM(RTRIM(PartName))) > 0)
    );
END
GO
