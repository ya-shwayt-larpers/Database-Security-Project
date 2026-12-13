USE SRMS_DB;
GO
-- PART 1: APPLY NO WRITE DOWN  (run AFTER the system was used / tested in Permission Matrix mode)
-- Owner: Janna
-- Run order: 01 -> 02_rbac -> 99_seed -> 03_mls -> 03b -> [test the matrix] -> 03d (this file)
-- Undo      : 03e_mls_nwd_restore.sql
-- Safe to run more than once (REVOKE of something already revoked changes nothing).

PRINT '============================================================';
PRINT 'APPLYING NO WRITE DOWN';
PRINT 'Rule: a user may NOT write into an object classified LOWER than his clearance';
PRINT '============================================================';
PRINT '';

IF OBJECT_ID(N'dbo.MLS_Config', N'U') IS NULL OR OBJECT_ID(N'dbo.sp_Grades_Edit', N'P') IS NULL
    THROW 52910, N'Run 02_rbac.sql, 03_mls.sql and 03b_mls_rbac_integration.sql first.', 1;

-- 
-- PART 2: WHICH (procedure, role) PAIRS WRITE DOWN?
--   role clearance = highest ClearanceLevel of the users of that role (from dbo.Users)
--   target level   = dbo.TableClassification of the table the procedure writes
-- 
SELECT  t.ProcName,
        t.RoleName,
        r.RoleClearance,
        t.TargetTable,
        tc.ClassificationLevel AS TargetLevel,
        CASE WHEN r.RoleClearance > tc.ClassificationLevel THEN N'WRITE DOWN -> REVOKE'
             ELSE N'allowed (same level or write up)' END AS Decision
FROM (VALUES (N'sp_Grades_Edit',     N'Admin',      N'Grades'),
             (N'sp_Grades_Edit',     N'Instructor', N'Grades'),
             (N'sp_Attendance_Edit', N'Admin',      N'Attendance'),
             (N'sp_Attendance_Edit', N'Instructor', N'Attendance'),
             (N'sp_Attendance_Edit', N'TA',         N'Attendance'),
             (N'sp_Profile_Edit',    N'Instructor', N'Instructors'),
             (N'sp_Profile_Edit',    N'TA',         N'TAs'),
             (N'sp_Users_Manage',    N'Admin',      N'Users')) AS t (ProcName, RoleName, TargetTable)
JOIN (SELECT Role, MAX(ClearanceLevel) AS RoleClearance FROM dbo.Users GROUP BY Role) AS r ON r.Role = t.RoleName
JOIN dbo.TableClassification AS tc ON tc.TableName = t.TargetTable
ORDER BY t.ProcName, t.RoleName;
PRINT '';

-- 
-- PART 3: PERMISSIONS BEFORE
-- 
PRINT '--- EXECUTE permissions BEFORE (Permission Matrix) ---';
SELECT OBJECT_NAME(p.major_id) AS ProcName, r.name AS RoleName, p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals  r ON r.principal_id = p.grantee_principal_id
WHERE  p.class = 1 AND p.permission_name = N'EXECUTE'
  AND  OBJECT_NAME(p.major_id) IN (N'sp_Grades_Edit', N'sp_Attendance_Edit', N'sp_Profile_Edit')
  AND  r.name LIKE N'SRMS[_]%'
ORDER BY ProcName, RoleName;
PRINT '';

-- 
-- PART 4: REVOKE the write-down pairs (the GRANTs came from 02_rbac.sql section 7.2)
-- 
REVOKE EXECUTE ON dbo.sp_Grades_Edit     FROM SRMS_Admin;        -- Admin (3)      -> Grades      (Secret 2)
REVOKE EXECUTE ON dbo.sp_Attendance_Edit FROM SRMS_Admin;        -- Admin (3)      -> Attendance  (Secret 2)
REVOKE EXECUTE ON dbo.sp_Profile_Edit    FROM SRMS_Instructor;   -- Instructor (2) -> Instructors (Confidential 1)
REVOKE EXECUTE ON dbo.sp_Profile_Edit    FROM SRMS_TA;           -- TA (2)         -> TAs         (Confidential 1)

-- 
-- PART 5: switch ON the procedure-level check (second layer, per USER clearance)
-- 
UPDATE dbo.MLS_Config SET SettingValue = N'ON' WHERE SettingName = N'NoWriteDown';

PRINT '--- EXECUTE permissions AFTER ---';
SELECT OBJECT_NAME(p.major_id) AS ProcName, r.name AS RoleName, p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals  r ON r.principal_id = p.grantee_principal_id
WHERE  p.class = 1 AND p.permission_name = N'EXECUTE'
  AND  OBJECT_NAME(p.major_id) IN (N'sp_Grades_Edit', N'sp_Attendance_Edit', N'sp_Profile_Edit')
  AND  r.name LIKE N'SRMS[_]%'
ORDER BY ProcName, RoleName;

SELECT SettingName, SettingValue FROM dbo.MLS_Config;
PRINT '';
PRINT 'No Write Down is now ON (permission level + procedure level).';
GO
