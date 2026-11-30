/* ------------------------------------------------------------------
   Option 1 - JOB_CARD
   JOB_CARD is created by the EF Core migration (InitialCreate).
   This script extends it for the job card backend. It is safe to run
   many times: every step checks first.
   ------------------------------------------------------------------ */

-- 1. New columns -----------------------------------------------------
IF COL_LENGTH(N'dbo.JOB_CARD', N'CustomerName') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD CustomerName nvarchar(80) NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'Notes') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD Notes nvarchar(500) NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'AssignedMechanicId') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD AssignedMechanicId nvarchar(450) NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'CompletedAt') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD CompletedAt datetime2 NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'CompletedBy') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD CompletedBy nvarchar(256) NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'InvoiceId') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD InvoiceId int NULL;
GO
IF COL_LENGTH(N'dbo.JOB_CARD', N'CreatedAt') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD CreatedAt datetime2 NOT NULL
        CONSTRAINT DF_JOB_CARD_CreatedAt DEFAULT (SYSUTCDATETIME());
GO
-- Row version for optimistic concurrency (two people editing one job card)
IF COL_LENGTH(N'dbo.JOB_CARD', N'RowVer') IS NULL
    ALTER TABLE dbo.JOB_CARD ADD RowVer rowversion;
GO

-- 2. Status: make it a short, constrained column ---------------------
UPDATE dbo.JOB_CARD
SET Status = N'Pending'
WHERE Status NOT IN (N'Pending', N'In Progress', N'Waiting for Parts', N'Completed');
GO
IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID(N'dbo.JOB_CARD') AND name = N'Status' AND max_length = -1)
    ALTER TABLE dbo.JOB_CARD ALTER COLUMN Status nvarchar(30) NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_JOB_CARD_Status')
    ALTER TABLE dbo.JOB_CARD ADD CONSTRAINT CK_JOB_CARD_Status
        CHECK (Status IN (N'Pending', N'In Progress', N'Waiting for Parts', N'Completed'));
GO

-- 3. Foreign keys ----------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_JOB_CARD_Mechanic')
    ALTER TABLE dbo.JOB_CARD ADD CONSTRAINT FK_JOB_CARD_Mechanic
        FOREIGN KEY (AssignedMechanicId) REFERENCES dbo.USER_ACCOUNT (Id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_JOB_CARD_Invoice')
    ALTER TABLE dbo.JOB_CARD ADD CONSTRAINT FK_JOB_CARD_Invoice
        FOREIGN KEY (InvoiceId) REFERENCES dbo.INVOICE (Id);
GO

-- 4. Indexes for the job board and the search API ---------------------
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_JOB_CARD_Status_DateOpened'
               AND object_id = OBJECT_ID(N'dbo.JOB_CARD'))
    CREATE INDEX IX_JOB_CARD_Status_DateOpened ON dbo.JOB_CARD (Status, DateOpened);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_JOB_CARD_AssignedMechanicId'
               AND object_id = OBJECT_ID(N'dbo.JOB_CARD'))
    CREATE INDEX IX_JOB_CARD_AssignedMechanicId ON dbo.JOB_CARD (AssignedMechanicId);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_JOB_CARD_VehicleNo'
               AND object_id = OBJECT_ID(N'dbo.JOB_CARD'))
    CREATE INDEX IX_JOB_CARD_VehicleNo ON dbo.JOB_CARD (VehicleNo);
GO

-- 5. Running job number (JC-00001, JC-00002, ...) --------------------
IF OBJECT_ID(N'dbo.seq_JobCardNo', N'SO') IS NULL
    CREATE SEQUENCE dbo.seq_JobCardNo AS int START WITH 1 INCREMENT BY 1;
GO
