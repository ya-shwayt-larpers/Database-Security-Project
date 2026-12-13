USE SRMS_DB;
GO
/*==============================================================================
  03_MLS.sql  -  Multilevel Security (Bell-LaPadula)             Owner: Janna
  Run order: 01_schema -> 02_rbac -> 99_seed_data -> 03_mls -> 03a_mls_views -> 03b_mls_rbac_integration
  Safe to run more than once. Creates NEW objects only (no DROP / DELETE / TRUNCATE,
  no change to roles, users, GRANT, DENY or REVOKE).

  LEVELS   : 0 Unclassified, 1 Confidential, 2 Secret, 3 Top Secret
  SUBJECT  : dbo.Users.ClearanceLevel
  OBJECT   : <table>.ClearanceLevel (row) and dbo.TableClassification (whole table)

  RULES
    No Read Up    (Simple Security) : read  allowed only if UserClearance >= ObjectLevel
    No Write Down (*-Property)      : write allowed only if UserClearance <= ObjectLevel   [BONUS]
                                      -> OFF by default (system works exactly as the Permission Matrix).
                                         Switched ON later by 03d_mls_nwd_apply.sql (or the before/after demo),
                                         undone by 03e_mls_nwd_restore.sql.

  ERROR NUMBERS (chosen so they never collide with RBAC's 50001 / 51002-51011)
    52001 No Read Up violation     52002 No Write Down violation
    52003 unknown user / object    

  HOW IT FITS THE EXISTING ARCHITECTURE
    - Application logins (srms_*) have DENY SELECT/INSERT/UPDATE/DELETE on SCHEMA::dbo,
      so they reach data only through procedures. The MLS objects below are called
      only from inside those procedures (ownership chaining, same owner = dbo).
    - Nothing here is granted to any role on purpose: every MLS procedure/function
      takes @UserID as a parameter, so it must NOT be callable directly by a login.
==============================================================================*/


--------------------------------------------------------------------------------
-- 1. SUPPORT TABLES
--------------------------------------------------------------------------------

---------------<< 1.1 audit log of every MLS decision >>----------------
IF OBJECT_ID(N'dbo.MLS_AuditLog', N'U') IS NULL
CREATE TABLE dbo.MLS_AuditLog (
    LogID          INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    UserID         INT           NULL,
    UserClearance  INT           NULL,
    Operation      NVARCHAR(10)  NOT NULL,      -- READ / WRITE / WRITE_OFF (write-down allowed because the switch is OFF)
    ObjectName     NVARCHAR(100) NOT NULL,
    ObjectLevel    INT           NULL,
    Allowed        BIT           NOT NULL,
    LogDate        DATETIME      NOT NULL DEFAULT (GETDATE())
);
GO

---------------<< 1.2 MLS settings: the No Write Down switch >>----------------
-- NoWriteDown = OFF : system behaves exactly like the Permission Matrix (Phase 1 / "before").
-- NoWriteDown = ON  : Bell-LaPadula *-property is enforced inside sp_MLS_EnforceWrite (Phase 2 / "after").
-- Changed only by 03d / 03e / the demo script, always together with the matching GRANT / REVOKE.
IF OBJECT_ID(N'dbo.MLS_Config', N'U') IS NULL
CREATE TABLE dbo.MLS_Config (
    SettingName   NVARCHAR(50) NOT NULL,
    SettingValue  NVARCHAR(10) NOT NULL,
    CONSTRAINT PK_MLS_Config       PRIMARY KEY (SettingName),
    CONSTRAINT CK_MLS_Config_Value CHECK (SettingValue IN (N'ON', N'OFF'))
);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.MLS_Config WHERE SettingName = N'NoWriteDown')
    INSERT dbo.MLS_Config (SettingName, SettingValue) VALUES (N'NoWriteDown', N'OFF');
GO


--------------------------------------------------------------------------------
-- 2. HELPER FUNCTIONS
--------------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_MLS_UserClearance (@UserID INT)
RETURNS INT
AS
BEGIN
    RETURN (SELECT ClearanceLevel FROM dbo.Users WHERE UserID = @UserID);   -- NULL if unknown
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_MLS_TableLevel (@TableName NVARCHAR(50))
RETURNS INT
AS
BEGIN
    RETURN (SELECT ClassificationLevel FROM dbo.TableClassification WHERE TableName = @TableName);
END;
GO

-- Simple Security Property: No Read Up
CREATE OR ALTER FUNCTION dbo.fn_MLS_CanRead (@UserClr INT, @ObjectLevel INT)
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN @UserClr IS NOT NULL AND @ObjectLevel IS NOT NULL
                 AND @UserClr >= @ObjectLevel THEN 1 ELSE 0 END;
END;
GO

-- *-Property: No Write Down
CREATE OR ALTER FUNCTION dbo.fn_MLS_CanWrite (@UserClr INT, @ObjectLevel INT)
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN @UserClr IS NOT NULL AND @ObjectLevel IS NOT NULL
                 AND @UserClr <= @ObjectLevel THEN 1 ELSE 0 END;
END;
GO


--------------------------------------------------------------------------------
-- 3. ENFORCEMENT PROCEDURES (called by the RBAC procedures)
--------------------------------------------------------------------------------

---------------<< 3.1 No Read Up >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_MLS_EnforceRead
    @UserID INT, @ObjectName NVARCHAR(100), @ObjectLevel INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Clr INT = dbo.fn_MLS_UserClearance(@UserID);
    IF @Clr IS NULL         THROW 52003, N'MLS: unknown user.', 1;
    IF @ObjectLevel IS NULL THROW 52003, N'MLS: unknown object classification.', 1;

    DECLARE @Ok BIT = dbo.fn_MLS_CanRead(@Clr, @ObjectLevel);

    INSERT dbo.MLS_AuditLog (UserID, UserClearance, Operation, ObjectName, ObjectLevel, Allowed)
    VALUES (@UserID, @Clr, N'READ', @ObjectName, @ObjectLevel, @Ok);

    IF @Ok = 0
    BEGIN
        DECLARE @Msg NVARCHAR(300) = CONCAT(N'MLS violation (No Read Up): clearance ', @Clr,
                    N' cannot read ', @ObjectName, N' (classification ', @ObjectLevel, N').');
        THROW 52001, @Msg, 1;
    END
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_MLS_EnforceReadTable
    @UserID INT, @TableName NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Lvl INT = dbo.fn_MLS_TableLevel(@TableName);
    EXEC dbo.sp_MLS_EnforceRead @UserID, @TableName, @Lvl;
END;
GO

---------------<< 3.2 No Write Down (BONUS) >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_MLS_EnforceWrite
    @UserID INT, @ObjectName NVARCHAR(100), @ObjectLevel INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Clr INT = dbo.fn_MLS_UserClearance(@UserID);
    IF @Clr IS NULL         THROW 52003, N'MLS: unknown user.', 1;
    IF @ObjectLevel IS NULL THROW 52003, N'MLS: unknown object classification.', 1;

    DECLARE @NwdOn  BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.MLS_Config
                                            WHERE SettingName = N'NoWriteDown' AND SettingValue = N'ON')
                               THEN 1 ELSE 0 END;
    DECLARE @Strict BIT = dbo.fn_MLS_CanWrite(@Clr, @ObjectLevel);       -- 1 = no write-down
    DECLARE @Ok     BIT = CASE WHEN @NwdOn = 0 OR @Strict = 1 THEN 1 ELSE 0 END;

    -- WRITE_OFF = a write-down that was let through only because the switch is OFF (matrix mode)
    INSERT dbo.MLS_AuditLog (UserID, UserClearance, Operation, ObjectName, ObjectLevel, Allowed)
    VALUES (@UserID, @Clr,
            CASE WHEN @NwdOn = 0 AND @Strict = 0 THEN N'WRITE_OFF' ELSE N'WRITE' END,
            @ObjectName, @ObjectLevel, @Ok);

    IF @Ok = 0
    BEGIN
        DECLARE @Msg NVARCHAR(300) = CONCAT(N'MLS violation (No Write Down): clearance ', @Clr,
                    N' cannot write to ', @ObjectName, N' (classification ', @ObjectLevel, N').');
        THROW 52002, @Msg, 1;
    END
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_MLS_EnforceWriteTable
    @UserID INT, @TableName NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Lvl INT = dbo.fn_MLS_TableLevel(@TableName);
    EXEC dbo.sp_MLS_EnforceWrite @UserID, @TableName, @Lvl;
END;
GO


--------------------------------------------------------------------------------
-- 4. CLASSIFICATION VIEWS
--    Created by 03a_mls_views.sql (28 real CREATE VIEW statements, Section 8 approach).
--    They need dbo.fn_MLS_TableLevel from this file, so 03a runs AFTER 03_mls.sql.
--    (The inline table-valued functions tvf_MLS_* of the earlier version were removed.)
--------------------------------------------------------------------------------

PRINT '03_mls.sql finished. No Write Down switch = OFF (matrix mode). Nothing was granted to any role (by design). Next: 03a_mls_views.sql';
GO
