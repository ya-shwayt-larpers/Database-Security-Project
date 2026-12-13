USE SRMS_DB;
GO
-- PART 1: RESTORE PERMISSION MATRIX MODE  (undo of 03d_mls_nwd_apply.sql)
-- Owner: Janna
-- Re-GRANTs exactly the four EXECUTE permissions that 02_rbac.sql section 7.2 had given and
-- 03d revoked, and switches the procedure-level No Write Down check OFF.
-- Safe to run more than once. Does not touch any DENY.

IF OBJECT_ID(N'dbo.MLS_Config', N'U') IS NULL OR OBJECT_ID(N'dbo.sp_Grades_Edit', N'P') IS NULL
    THROW 52911, N'Run 02_rbac.sql, 03_mls.sql and 03b_mls_rbac_integration.sql first.', 1;

GRANT EXECUTE ON dbo.sp_Grades_Edit     TO SRMS_Admin;
GRANT EXECUTE ON dbo.sp_Attendance_Edit TO SRMS_Admin;
GRANT EXECUTE ON dbo.sp_Profile_Edit    TO SRMS_Instructor;
GRANT EXECUTE ON dbo.sp_Profile_Edit    TO SRMS_TA;

UPDATE dbo.MLS_Config SET SettingValue = N'OFF' WHERE SettingName = N'NoWriteDown';

SELECT OBJECT_NAME(p.major_id) AS ProcName, r.name AS RoleName, p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals  r ON r.principal_id = p.grantee_principal_id
WHERE  p.class = 1 AND p.permission_name = N'EXECUTE'
  AND  OBJECT_NAME(p.major_id) IN (N'sp_Grades_Edit', N'sp_Attendance_Edit', N'sp_Profile_Edit')
  AND  r.name LIKE N'SRMS[_]%'
ORDER BY ProcName, RoleName;

SELECT SettingName, SettingValue FROM dbo.MLS_Config;
PRINT 'Permission Matrix mode restored: No Write Down is OFF.';
GO
