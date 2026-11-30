/* Option 1 - SQL Server database roles, one per AutoTrack user role.
   (The web app itself connects with one login; these roles are the
   least-privilege model for the database and are tested in
   Database/tests/Security_RoleChecks.test.sql.) */
IF DATABASE_PRINCIPAL_ID(N'role_owner') IS NULL     CREATE ROLE role_owner;
GO
IF DATABASE_PRINCIPAL_ID(N'role_frontdesk') IS NULL CREATE ROLE role_frontdesk;
GO
IF DATABASE_PRINCIPAL_ID(N'role_mechanic') IS NULL  CREATE ROLE role_mechanic;
GO
IF DATABASE_PRINCIPAL_ID(N'role_customer') IS NULL  CREATE ROLE role_customer;
GO
