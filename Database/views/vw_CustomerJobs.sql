/* Option 1 - what a CUSTOMER may see: only their own jobs, with the total but
   without mechanic or internal notes. The customer's user id comes from
   SESSION_CONTEXT('UserId'); when it is not set the view returns no rows. */
CREATE OR ALTER VIEW dbo.vw_CustomerJobs
AS
SELECT b.Id,
       b.JobNo,
       b.VehicleNo,
       b.Complaint,
       b.Status,
       b.DateOpened,
       b.GrandTotal
FROM dbo.vw_JobBoard AS b
WHERE b.CustomerId = CONVERT(nvarchar(450), SESSION_CONTEXT(N'UserId'));
GO
