-- Staff use the quotation views and write procedures. The web application calls
-- RespondToQuotation under its configured login after checking the Identity role
-- and supplying the authenticated customer ID. SQL end-user roles cannot pass
-- their own customer ID or invoke the conversion procedure directly.
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.QUOTATION
    TO role_owner, role_frontdesk, role_mechanic, role_customer;
DENY INSERT, UPDATE, DELETE ON dbo.QUOTATION_ITEM
    TO role_owner, role_frontdesk, role_mechanic, role_customer;

GRANT SELECT ON dbo.QUOTATION_ITEM TO role_owner, role_frontdesk;
GRANT SELECT ON dbo.QUOTATION_REVISION TO role_owner, role_frontdesk;
GRANT SELECT ON dbo.QUOTATION_REVISION_ITEM TO role_owner, role_frontdesk;
DENY SELECT ON dbo.QUOTATION_REVISION TO role_mechanic, role_customer;
DENY SELECT ON dbo.QUOTATION_REVISION_ITEM TO role_mechanic, role_customer;
DENY INSERT, UPDATE, DELETE ON dbo.QUOTATION_REVISION TO role_owner, role_frontdesk, role_mechanic, role_customer;
DENY INSERT, UPDATE, DELETE ON dbo.QUOTATION_REVISION_ITEM TO role_owner, role_frontdesk, role_mechanic, role_customer;
DENY EXECUTE ON dbo.CaptureQuotationRevision TO role_owner, role_frontdesk, role_mechanic, role_customer;
GRANT SELECT ON dbo.vw_QuotationSummary TO role_owner, role_frontdesk;
GRANT SELECT ON dbo.vw_QuotationAudit TO role_owner, role_frontdesk;
GRANT SELECT ON dbo.vw_QuotationMonthlyStats TO role_owner;
GRANT EXECUTE ON dbo.SaveQuotation TO role_owner, role_frontdesk;
GRANT EXECUTE ON dbo.SendQuotation TO role_owner, role_frontdesk;
GRANT EXECUTE ON dbo.ApproveQuotationDiscount TO role_owner;
DENY EXECUTE ON dbo.ApproveQuotationDiscount TO role_frontdesk, role_mechanic, role_customer;
GRANT EXECUTE ON dbo.ExpireQuotations TO role_owner, role_frontdesk;
GRANT EXECUTE, REFERENCES ON TYPE::dbo.QuotationItemInput TO role_owner, role_frontdesk;

DENY SELECT ON dbo.QUOTATION_ITEM TO role_mechanic, role_customer;
DENY SELECT ON dbo.vw_QuotationSummary TO role_mechanic, role_customer;
DENY SELECT ON dbo.vw_QuotationAudit TO role_mechanic, role_customer;
DENY SELECT ON dbo.vw_QuotationMonthlyStats TO role_frontdesk, role_mechanic, role_customer;
DENY EXECUTE ON dbo.SaveQuotation TO role_mechanic, role_customer;
DENY EXECUTE ON dbo.SendQuotation TO role_mechanic, role_customer;
DENY EXECUTE ON dbo.ExpireQuotations TO role_mechanic, role_customer;
DENY EXECUTE ON dbo.RespondToQuotation TO role_owner, role_frontdesk, role_mechanic, role_customer;
DENY EXECUTE ON dbo.ConvertQuotationToJobCard TO role_owner, role_frontdesk, role_mechanic, role_customer;
GO
