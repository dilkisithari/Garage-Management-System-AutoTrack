/* Option 1 - what a MECHANIC may see: only their own jobs, no prices and no
   customer details. The mechanic's user id comes from
   SESSION_CONTEXT('UserId'); when it is not set the view returns no rows. */
CREATE OR ALTER VIEW dbo.vw_MechanicJobs
AS
SELECT jc.Id,
       jc.JobNo,
       jc.VehicleNo,
       jc.Complaint,
       jc.Notes,
       jc.Status,
       jc.DateOpened
FROM dbo.JOB_CARD AS jc
WHERE jc.AssignedMechanicId = CONVERT(nvarchar(450), SESSION_CONTEXT(N'UserId'));
GO
