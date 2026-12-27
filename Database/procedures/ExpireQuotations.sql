CREATE OR ALTER PROCEDURE dbo.ExpireQuotations
    @QuotationId int = NULL,
    @CustomerId nvarchar(450) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now datetime2 = SYSUTCDATETIME();
    DECLARE @PreviousActor sql_variant = SESSION_CONTEXT(N'ActorUsername');

    -- A page visit can start the sweep, but the expiry is a system decision.
    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = N'System (quotation expiry)';
    BEGIN TRY
        UPDATE dbo.QUOTATION
        SET Status = N'Expired'
        WHERE Status = N'Sent' AND ExpiresAt <= @Now
          AND (@QuotationId IS NULL OR Id = @QuotationId)
          AND (@CustomerId IS NULL OR CustomerId = @CustomerId);
    END TRY
    BEGIN CATCH
        EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
        THROW;
    END CATCH;
    EXEC sys.sp_set_session_context @key = N'ActorUsername', @value = @PreviousActor;
END;
GO

-- The existing startup runner also catches up after downtime.
EXEC dbo.ExpireQuotations;
GO
