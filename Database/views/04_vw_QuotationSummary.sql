CREATE OR ALTER VIEW dbo.vw_QuotationSummary
AS
SELECT q.Id, q.QuoteNo, q.CustomerId, q.VehicleId,
       customer.FullName AS CustomerName,
       customer.Email AS CustomerEmail,
       customer.PhoneNumber AS CustomerPhone,
       vehicle.VehicleNo, vehicle.Model AS VehicleModel,
       q.CustomerRequest, q.Mileage, q.Notes, q.Status, q.CreatedAt,
       CONVERT(date, q.ExpiresAt) AS ExpiryDate, q.ExpiresAt,
       q.DiscountPercent, q.DiscountApprovedAt, q.IncludeVat, q.PartsSubtotal, q.LabourSubtotal,
       q.NetSubtotal, q.DiscountAmount, q.VatAmount, q.GrandTotal, q.RowVer,
       q.ConvertedJobCardId, job.JobNo AS ConvertedJobCardNo
FROM dbo.QUOTATION AS q
INNER JOIN dbo.USER_ACCOUNT AS customer ON customer.Id = q.CustomerId
INNER JOIN dbo.CUSTOMER_VEHICLE AS vehicle ON vehicle.Id = q.VehicleId
LEFT JOIN dbo.JOB_CARD AS job ON job.Id = q.ConvertedJobCardId;
GO
