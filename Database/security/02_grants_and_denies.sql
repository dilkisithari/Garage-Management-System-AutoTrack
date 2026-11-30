/* Option 1 - GRANT / DENY for the job card objects. Safe to run many times.

   Idea:
     Owner / Front desk : read and write job cards, run CompleteJobCard
     Mechanic           : NO direct table access; reads vw_MechanicJobs (own jobs,
                          no prices), updates the 'done' flag of tasks, uses timers
     Customer           : reads vw_CustomerJobs (own jobs only)
     Nobody             : deletes job cards (history must stay)

   Views and procedures are owned by dbo, so ownership chaining lets them read
   the base tables even when the caller is DENIED on those tables. That is what
   makes the restricted views work. */

-- ---------- Owner ----------
GRANT SELECT, INSERT, UPDATE         ON dbo.JOB_CARD           TO role_owner;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_TASK           TO role_owner;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_PART           TO role_owner;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_LABOUR         TO role_owner;
GRANT SELECT                         ON dbo.JOB_STATUS_HISTORY TO role_owner;
GRANT SELECT, INSERT, UPDATE         ON dbo.JOB_TIME_ENTRY     TO role_owner;
GRANT SELECT                         ON dbo.vw_JobBoard        TO role_owner;
GRANT EXECUTE                        ON dbo.CompleteJobCard    TO role_owner;
GRANT EXECUTE                        ON dbo.usp_RefreshJobCardSummary TO role_owner;

-- ---------- Front desk ----------
GRANT SELECT, INSERT, UPDATE         ON dbo.JOB_CARD           TO role_frontdesk;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_TASK           TO role_frontdesk;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_PART           TO role_frontdesk;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.JOB_LABOUR         TO role_frontdesk;
GRANT SELECT                         ON dbo.JOB_STATUS_HISTORY TO role_frontdesk;
GRANT SELECT                         ON dbo.JOB_TIME_ENTRY     TO role_frontdesk;
GRANT SELECT                         ON dbo.vw_JobBoard        TO role_frontdesk;
GRANT EXECUTE                        ON dbo.CompleteJobCard    TO role_frontdesk;
GRANT EXECUTE                        ON dbo.usp_RefreshJobCardSummary TO role_frontdesk;
DENY  SELECT                         ON dbo.AUDIT_LOG          TO role_frontdesk;

-- ---------- Mechanic ----------
GRANT SELECT                         ON dbo.vw_MechanicJobs    TO role_mechanic;
GRANT SELECT                         ON dbo.JOB_TASK           TO role_mechanic;
GRANT UPDATE (IsDone)                ON dbo.JOB_TASK           TO role_mechanic;
GRANT SELECT, INSERT, UPDATE         ON dbo.JOB_TIME_ENTRY     TO role_mechanic;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_CARD           TO role_mechanic;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_PART           TO role_mechanic;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_LABOUR         TO role_mechanic;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.INVOICE            TO role_mechanic;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.PAYMENT            TO role_mechanic;
DENY SELECT                          ON dbo.AUDIT_LOG          TO role_mechanic;
DENY EXECUTE                         ON dbo.CompleteJobCard    TO role_mechanic;

-- ---------- Customer ----------
GRANT SELECT                         ON dbo.vw_CustomerJobs    TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_CARD           TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_TASK           TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_PART           TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_LABOUR         TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_STATUS_HISTORY TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.JOB_TIME_ENTRY     TO role_customer;
DENY SELECT, INSERT, UPDATE, DELETE  ON dbo.STOCK              TO role_customer;
DENY SELECT                          ON dbo.AUDIT_LOG          TO role_customer;
DENY EXECUTE                         ON dbo.CompleteJobCard    TO role_customer;

-- ---------- Nobody deletes a job card ----------
DENY DELETE ON dbo.JOB_CARD TO role_owner, role_frontdesk, role_mechanic, role_customer;
GO
