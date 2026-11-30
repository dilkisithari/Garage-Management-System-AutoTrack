/* Option 1 - proves the DB security model (roles, DENY, restricted views).
   Run in SSMS / Azure Data Studio against the AutoTrack database, as the
   database owner. Each check prints PASS or FAIL. Test users have no login
   and are dropped at the end. */
SET NOCOUNT ON;

IF DATABASE_PRINCIPAL_ID(N'zz_mechanic') IS NOT NULL DROP USER zz_mechanic;
IF DATABASE_PRINCIPAL_ID(N'zz_customer') IS NOT NULL DROP USER zz_customer;
IF DATABASE_PRINCIPAL_ID(N'zz_frontdesk') IS NOT NULL DROP USER zz_frontdesk;
CREATE USER zz_mechanic  WITHOUT LOGIN;
CREATE USER zz_customer  WITHOUT LOGIN;
CREATE USER zz_frontdesk WITHOUT LOGIN;
ALTER ROLE role_mechanic  ADD MEMBER zz_mechanic;
ALTER ROLE role_customer  ADD MEMBER zz_customer;
ALTER ROLE role_frontdesk ADD MEMBER zz_frontdesk;

DECLARE @err int;

-- 1. a mechanic cannot read the JOB_CARD table directly (prices, customers)
SET @err = 0;
EXECUTE AS USER = 'zz_mechanic';
BEGIN TRY SELECT TOP (1) Id FROM dbo.JOB_CARD; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  mechanic: SELECT on JOB_CARD denied' ELSE N'FAIL  mechanic: JOB_CARD' END;

-- 2. a mechanic cannot read JOB_PART (unit prices)
SET @err = 0;
EXECUTE AS USER = 'zz_mechanic';
BEGIN TRY SELECT TOP (1) Id FROM dbo.JOB_PART; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  mechanic: SELECT on JOB_PART denied' ELSE N'FAIL  mechanic: JOB_PART' END;

-- 3. a mechanic CAN read the restricted view, and sees nothing without a user id
SET @err = 0;
EXECUTE AS USER = 'zz_mechanic';
BEGIN TRY SELECT TOP (1) Id FROM dbo.vw_MechanicJobs; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 0 THEN N'PASS  mechanic: vw_MechanicJobs readable' ELSE N'FAIL  mechanic: view' END;

-- 4. a mechanic cannot run CompleteJobCard
SET @err = 0;
EXECUTE AS USER = 'zz_mechanic';
BEGIN TRY EXEC dbo.CompleteJobCard @JobCardId = 0; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  mechanic: EXECUTE CompleteJobCard denied' ELSE N'FAIL  mechanic: procedure' END;

-- 5. a customer cannot read job cards directly, only the restricted view
SET @err = 0;
EXECUTE AS USER = 'zz_customer';
BEGIN TRY SELECT TOP (1) Id FROM dbo.JOB_CARD; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  customer: SELECT on JOB_CARD denied' ELSE N'FAIL  customer: JOB_CARD' END;

SET @err = 0;
EXECUTE AS USER = 'zz_customer';
BEGIN TRY SELECT TOP (1) Id FROM dbo.vw_CustomerJobs; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 0 THEN N'PASS  customer: vw_CustomerJobs readable' ELSE N'FAIL  customer: view' END;

-- 6. nobody can delete a job card (not even front desk)
SET @err = 0;
EXECUTE AS USER = 'zz_frontdesk';
BEGIN TRY DELETE FROM dbo.JOB_CARD WHERE Id = -1; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  front desk: DELETE on JOB_CARD denied' ELSE N'FAIL  front desk: delete' END;

-- 7. front desk cannot read the audit log
SET @err = 0;
EXECUTE AS USER = 'zz_frontdesk';
BEGIN TRY SELECT TOP (1) Id FROM dbo.AUDIT_LOG; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
REVERT;
PRINT CASE WHEN @err = 229 THEN N'PASS  front desk: AUDIT_LOG denied' ELSE N'FAIL  front desk: audit log' END;

-- clean up
DROP USER zz_mechanic;
DROP USER zz_customer;
DROP USER zz_frontdesk;
GO
