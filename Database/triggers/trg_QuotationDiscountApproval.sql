CREATE OR ALTER TRIGGER dbo.trg_QuotationDiscountApproval
ON dbo.QUOTATION
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- A draft may await approval. Publishing or accepting it requires approval.
    IF EXISTS (
        SELECT 1 FROM inserted
        WHERE Status IN (N'Sent', N'Accepted') AND DiscountPercent > 10
          AND (DiscountApprovedById IS NULL OR DiscountApprovedAt IS NULL)
    )
        THROW 51002, 'Discounts above 10% require Owner approval.', 1;

    -- Validate new approvals against Identity, including direct SQL updates.
    IF EXISTS (
        SELECT 1 FROM inserted AS i
        LEFT JOIN deleted AS d ON d.Id = i.Id
        WHERE (i.DiscountApprovedById IS NULL AND i.DiscountApprovedAt IS NOT NULL)
           OR (i.DiscountApprovedById IS NOT NULL AND (
                i.DiscountApprovedAt IS NULL OR i.DiscountPercent <= 10
                OR (d.DiscountApprovedById IS NOT NULL AND i.DiscountPercent <> d.DiscountPercent)
                OR ((d.DiscountApprovedById IS NULL OR d.DiscountApprovedById <> i.DiscountApprovedById
                     OR d.DiscountApprovedAt <> i.DiscountApprovedAt)
                    AND NOT EXISTS (
                        SELECT 1 FROM dbo.USER_ACCOUNT AS u
                        INNER JOIN dbo.AspNetUserRoles AS ur ON ur.UserId = u.Id
                        INNER JOIN dbo.AspNetRoles AS r ON r.Id = ur.RoleId
                        WHERE u.Id = i.DiscountApprovedById AND u.IsActive = 1 AND r.NormalizedName = N'OWNER'
                    ))
           ))
    )
        THROW 51006, 'A valid discount approval requires an active Owner.', 1;
END;
GO
