/* Option 1 - full job list with totals. Used by the board and the search API.
   Roles: Owner and Front Desk. Mechanics and customers get the restricted
   views below instead. */
CREATE OR ALTER VIEW dbo.vw_JobBoard
AS
SELECT jc.Id,
       jc.JobNo,
       jc.VehicleNo,
       jc.CustomerId,
       COALESCE(jc.CustomerName, cu.FullName, N'') AS CustomerName,
       jc.Complaint,
       jc.Status,
       jc.DateOpened,
       jc.AssignedMechanicId                       AS MechanicId,
       mu.FullName                                 AS MechanicName,
       CONVERT(decimal(18,2), COALESCE(p.Total, 0))                       AS PartsTotal,
       CONVERT(decimal(18,2), COALESCE(l.Total, 0))                       AS LabourTotal,
       CONVERT(decimal(18,2), COALESCE(p.Total, 0) + COALESCE(l.Total, 0)) AS GrandTotal,
       jc.InvoiceId
FROM dbo.JOB_CARD AS jc
LEFT JOIN dbo.USER_ACCOUNT AS cu ON cu.Id = jc.CustomerId
LEFT JOIN dbo.USER_ACCOUNT AS mu ON mu.Id = jc.AssignedMechanicId
OUTER APPLY (SELECT SUM(jp.Quantity * jp.UnitPrice) AS Total
             FROM dbo.JOB_PART AS jp WHERE jp.JobCardId = jc.Id) AS p
OUTER APPLY (SELECT SUM(jl.Hours * jl.Rate) AS Total
             FROM dbo.JOB_LABOUR AS jl WHERE jl.JobCardId = jc.Id) AS l;
GO
