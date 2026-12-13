USE SRMS_DB;
GO
/*==============================================================================
  03c_mls_tests.sql  -  MLS test suite                              Owner: Janna
  Run AFTER: 01_schema -> 02_rbac -> 99_seed_data -> 03_mls -> 03a_mls_views -> 03b_mls_rbac_integration
  How to run: connect as sysadmin/dbo, press Ctrl+A, then Execute (F5). One batch.

  The "Actual" column is produced by THIS script when it runs; nothing is hard-coded as passed.
  Result = PASS only if Actual = Expected.

  Notes
   - Every test that writes or changes clearance runs inside BEGIN TRAN ... ROLLBACK.
     No seed data is modified. Audit rows written inside a rolled-back test also roll back.
   - Error codes: 229 = SQL Server permission denied (RBAC GRANT/DENY layer)
                  50001 = RBAC procedure check      52001 = MLS No Read Up
                  52002 = MLS No Write Down         52003 = MLS unknown user/object
   - The suite works in BOTH modes. It reads the mode (dbo.MLS_Config 'NoWriteDown' ON/OFF) and the
     EXECUTE grants, and computes what each write-down test must return:
        OFF (Permission Matrix mode): the write is allowed
        ON  (after 03d)             : E229 where the EXECUTE grant was revoked, E52002 where the
                                      procedure-level check stops it.
==============================================================================*/
REVERT;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'tempdb..#T') IS NOT NULL DROP TABLE #T;
CREATE TABLE #T (
    TestNo      INT           NOT NULL,
    Area        NVARCHAR(20)  NOT NULL,
    Description NVARCHAR(200) NOT NULL,
    Expected    NVARCHAR(40)  NOT NULL,
    Actual      NVARCHAR(40)  NULL,
    Detail      NVARCHAR(400) NULL,
    Result AS (CASE WHEN Expected = Actual THEN N'PASS' ELSE N'FAIL' END)
);

DECLARE @admin INT = (SELECT UserID FROM dbo.Users WHERE Username = N'admin1');
DECLARE @inst  INT = (SELECT UserID FROM dbo.Users WHERE Username = N'instructor1');
DECLARE @ta    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'ta1');
DECLARE @s1    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'student1');
DECLARE @s2    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'student2');
DECLARE @guest INT = (SELECT UserID FROM dbo.Users WHERE Username = N'guest1');

IF @admin IS NULL OR @inst IS NULL OR @ta IS NULL OR @s1 IS NULL OR @s2 IS NULL OR @guest IS NULL
    THROW 52900, N'Seed users not found. Run 01_schema, 02_rbac, 99_seed_data first.', 1;
IF OBJECT_ID(N'dbo.sp_MLS_EnforceRead', N'P') IS NULL
    THROW 52901, N'03_mls.sql has not been run.', 1;
IF OBJECT_ID(N'dbo.MLS_Grades_SecretView', N'V') IS NULL OR OBJECT_ID(N'dbo.MLS_Users_TopSecretView', N'V') IS NULL
    THROW 52903, N'03a_mls_views.sql has not been run.', 1;
IF CHARINDEX(N'sp_MLS_Enforce', OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_Grades_Edit'))) = 0
    THROW 52902, N'03b_mls_rbac_integration.sql has not been run (sp_Grades_Edit has no MLS call).', 1;

-- mode of the system: No Write Down OFF (Permission Matrix mode) or ON (after 03d)
DECLARE @nwdOn BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.MLS_Config WHERE SettingName = N'NoWriteDown' AND SettingValue = N'ON') THEN 1 ELSE 0 END;
DECLARE @xNwd  NVARCHAR(40) = CASE WHEN @nwdOn = 1 THEN N'E52002' ELSE N'ALLOW' END;   -- direct No-Write-Down check
PRINT CONCAT(N'No Write Down is ', CASE WHEN @nwdOn = 1 THEN N'ON' ELSE N'OFF (Permission Matrix mode)' END);

-- is the EXECUTE grant of 02_rbac.sql section 7.2 still there? (03d revokes four of them)
DECLARE @gAdmGr   INT = CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions p WHERE p.class = 1 AND p.major_id = OBJECT_ID(N'dbo.sp_Grades_Edit')     AND p.permission_name = N'EXECUTE' AND p.state IN ('G','W') AND p.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'SRMS_Admin'))      THEN 1 ELSE 0 END;
DECLARE @gAdmAtt  INT = CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions p WHERE p.class = 1 AND p.major_id = OBJECT_ID(N'dbo.sp_Attendance_Edit') AND p.permission_name = N'EXECUTE' AND p.state IN ('G','W') AND p.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'SRMS_Admin'))      THEN 1 ELSE 0 END;
DECLARE @gInstPr  INT = CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions p WHERE p.class = 1 AND p.major_id = OBJECT_ID(N'dbo.sp_Profile_Edit')    AND p.permission_name = N'EXECUTE' AND p.state IN ('G','W') AND p.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'SRMS_Instructor')) THEN 1 ELSE 0 END;
DECLARE @gTAPr    INT = CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions p WHERE p.class = 1 AND p.major_id = OBJECT_ID(N'dbo.sp_Profile_Edit')    AND p.permission_name = N'EXECUTE' AND p.state IN ('G','W') AND p.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'SRMS_TA'))         THEN 1 ELSE 0 END;

-- expected result of the four write-down operations (matrix says YES, Bell-LaPadula says NO)
DECLARE @xAdmGr    NVARCHAR(40) = CASE WHEN @nwdOn = 0 THEN N'ALLOW' WHEN @gAdmGr  = 0 THEN N'E229' ELSE N'E52002' END;
DECLARE @xAdmAtt   NVARCHAR(40) = CASE WHEN @nwdOn = 0 THEN N'ALLOW' WHEN @gAdmAtt = 0 THEN N'E229' ELSE N'E52002' END;
DECLARE @xInstProf NVARCHAR(40) = CASE WHEN @nwdOn = 0 THEN N'ALLOW' WHEN @gInstPr = 0 THEN N'E229' ELSE N'E52002' END;
DECLARE @xTAProf   NVARCHAR(40) = CASE WHEN @nwdOn = 0 THEN N'ALLOW' WHEN @gTAPr   = 0 THEN N'E229' ELSE N'E52002' END;

DECLARE @en INT, @em NVARCHAR(400), @n INT, @v NVARCHAR(40);
DECLARE @rg TABLE (GradeID INT, StudentID INT, CourseID INT, GradeValue DECIMAL(5,2), DateEntered DATETIME, Published BIT);
DECLARE @ra TABLE (AttendanceID INT, StudentID INT, CourseID INT, Status BIT, DateRecorded DATETIME);
DECLARE @rc TABLE (CourseID INT, CourseName NVARCHAR(100), PublicInfo NVARCHAR(MAX));
DECLARE @ru TABLE (UserID INT, Username NVARCHAR(50), Role NVARCHAR(20), ClearanceLevel INT, StudentID INT, InstructorID INT, TAID INT);
DECLARE @rp TABLE (StudentID INT, FullName NVARCHAR(100), Email NVARCHAR(100), Phone NVARCHAR(20), DOB DATE, Department NVARCHAR(50));


-- ----------------------------------------------------------------------------
-- 1. Bell-LaPadula decision functions (pure logic)
-- ----------------------------------------------------------------------------

-- T1: CanRead(clr 2, object 2) - equal level is readable
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (1, N'Functions', N'CanRead(clr 2, object 2) - equal level is readable', N'1', CAST((SELECT dbo.fn_MLS_CanRead(2,2)) AS NVARCHAR(40)), @em);

-- T2: CanRead(clr 1, object 2) - No Read Up blocks
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (2, N'Functions', N'CanRead(clr 1, object 2) - No Read Up blocks', N'0', CAST((SELECT dbo.fn_MLS_CanRead(1,2)) AS NVARCHAR(40)), @em);

-- T3: CanRead(clr 0, object 3) - Guest cannot read Top Secret
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (3, N'Functions', N'CanRead(clr 0, object 3) - Guest cannot read Top Secret', N'0', CAST((SELECT dbo.fn_MLS_CanRead(0,3)) AS NVARCHAR(40)), @em);

-- T4: CanRead(clr 3, object 0) - reading down is allowed
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (4, N'Functions', N'CanRead(clr 3, object 0) - reading down is allowed', N'1', CAST((SELECT dbo.fn_MLS_CanRead(3,0)) AS NVARCHAR(40)), @em);

-- T5: CanWrite(clr 2, object 2) - same level is writable
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (5, N'Functions', N'CanWrite(clr 2, object 2) - same level is writable', N'1', CAST((SELECT dbo.fn_MLS_CanWrite(2,2)) AS NVARCHAR(40)), @em);

-- T6: CanWrite(clr 3, object 2) - No Write Down blocks
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (6, N'Functions', N'CanWrite(clr 3, object 2) - No Write Down blocks', N'0', CAST((SELECT dbo.fn_MLS_CanWrite(3,2)) AS NVARCHAR(40)), @em);

-- T7: CanWrite(clr 1, object 2) - writing up is allowed
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (7, N'Functions', N'CanWrite(clr 1, object 2) - writing up is allowed', N'1', CAST((SELECT dbo.fn_MLS_CanWrite(1,2)) AS NVARCHAR(40)), @em);

-- T8: CanRead/CanWrite with unknown (NULL) clearance deny
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (8, N'Functions', N'CanRead/CanWrite with unknown (NULL) clearance deny', N'0', CAST((SELECT CAST(dbo.fn_MLS_CanRead(NULL,0) AS INT) + CAST(dbo.fn_MLS_CanWrite(NULL,3) AS INT)) AS NVARCHAR(40)), @em);


-- ----------------------------------------------------------------------------
-- 2. Enforcement procedures called directly (as dbo)
-- ----------------------------------------------------------------------------

-- T9: Guest (0) reads Grades (Secret)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @guest, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (9, N'NoReadUp', N'Guest (0) reads Grades (Secret)', N'E52001', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T10: Guest (0) reads Courses (Unclassified)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @guest, N'Courses';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (10, N'NoReadUp', N'Guest (0) reads Courses (Unclassified)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T11: Admin (3) reads Users (Top Secret)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @admin, N'Users';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (11, N'NoReadUp', N'Admin (3) reads Users (Top Secret)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T12: Student (2) reads Users (Top Secret)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @s1, N'Users';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (12, N'NoReadUp', N'Student (2) reads Users (Top Secret)', N'E52001', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T13: Unknown user id 0
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable 0, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (13, N'NoReadUp', N'Unknown user id 0', N'E52003', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T14: Unknown table name
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @admin, N'NoSuchTable';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (14, N'NoReadUp', N'Unknown table name', N'E52003', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T15: Instructor (2) writes Courses (Unclassified) - mode dependent
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Courses';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (15, N'NoWriteDown', N'Instructor (2) writes Courses (Unclassified) - mode dependent', @xNwd, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T16: Instructor (2) writes Students (Confidential) - mode dependent
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Students';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (16, N'NoWriteDown', N'Instructor (2) writes Students (Confidential) - mode dependent', @xNwd, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T17: TA (2) writes Students (Confidential) - mode dependent
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @ta, N'Students';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (17, N'NoWriteDown', N'TA (2) writes Students (Confidential) - mode dependent', @xNwd, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T18: Instructor (2) writes Grades (Secret) - same level
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (18, N'NoWriteDown', N'Instructor (2) writes Grades (Secret) - same level', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T19: Instructor (2) writes Users (Top Secret) - write up is allowed by BLP (RBAC denies it separately)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Users';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (19, N'NoWriteDown', N'Instructor (2) writes Users (Top Secret) - write up is allowed by BLP (RBAC denies it separately)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T20: Admin (3) writes Grades (Secret) - mode dependent
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @admin, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (20, N'NoWriteDown', N'Admin (3) writes Grades (Secret) - mode dependent', @xNwd, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);


-- ----------------------------------------------------------------------------
-- 3. Classification views (real CREATE VIEW, one per table and clearance level) - row counts (as dbo)
-- ----------------------------------------------------------------------------

-- T21: 28 classification views exist (7 tables x 4 levels)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (21, N'Views', N'28 classification views exist (7 tables x 4 levels)', N'28', CAST((SELECT COUNT(*) FROM sys.views WHERE schema_id = SCHEMA_ID(N'dbo') AND name LIKE N'MLS[_]%View') AS NVARCHAR(40)), @em);

-- T22: PublicView (U=0): Courses = 3
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (22, N'Views', N'PublicView (U=0): Courses = 3', N'3', CAST((SELECT COUNT(*) FROM dbo.MLS_Courses_PublicView) AS NVARCHAR(40)), @em);

-- T23: PublicView (U=0): Students = 0
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (23, N'Views', N'PublicView (U=0): Students = 0', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Students_PublicView) AS NVARCHAR(40)), @em);

-- T24: PublicView (U=0): Grades = 0
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (24, N'Views', N'PublicView (U=0): Grades = 0', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Grades_PublicView) AS NVARCHAR(40)), @em);

-- T25: PublicView (U=0): Attendance = 0
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (25, N'Views', N'PublicView (U=0): Attendance = 0', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Attendance_PublicView) AS NVARCHAR(40)), @em);

-- T26: PublicView (U=0): Users = 0
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (26, N'Views', N'PublicView (U=0): Users = 0', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Users_PublicView) AS NVARCHAR(40)), @em);

-- T27: ConfidentialView (C=1): Courses = 3
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (27, N'Views', N'ConfidentialView (C=1): Courses = 3', N'3', CAST((SELECT COUNT(*) FROM dbo.MLS_Courses_ConfidentialView) AS NVARCHAR(40)), @em);

-- T28: ConfidentialView (C=1): Students = 6
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (28, N'Views', N'ConfidentialView (C=1): Students = 6', N'6', CAST((SELECT COUNT(*) FROM dbo.MLS_Students_ConfidentialView) AS NVARCHAR(40)), @em);

-- T29: ConfidentialView (C=1): Instructors = 1
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (29, N'Views', N'ConfidentialView (C=1): Instructors = 1', N'1', CAST((SELECT COUNT(*) FROM dbo.MLS_Instructors_ConfidentialView) AS NVARCHAR(40)), @em);

-- T30: ConfidentialView (C=1): TAs = 1
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (30, N'Views', N'ConfidentialView (C=1): TAs = 1', N'1', CAST((SELECT COUNT(*) FROM dbo.MLS_TAs_ConfidentialView) AS NVARCHAR(40)), @em);

-- T31: ConfidentialView (C=1): Grades = 0 (Secret)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (31, N'Views', N'ConfidentialView (C=1): Grades = 0 (Secret)', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Grades_ConfidentialView) AS NVARCHAR(40)), @em);

-- T32: ConfidentialView (C=1): Attendance = 0 (Secret)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (32, N'Views', N'ConfidentialView (C=1): Attendance = 0 (Secret)', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Attendance_ConfidentialView) AS NVARCHAR(40)), @em);

-- T33: ConfidentialView (C=1): Users = 0 (Top Secret)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (33, N'Views', N'ConfidentialView (C=1): Users = 0 (Top Secret)', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Users_ConfidentialView) AS NVARCHAR(40)), @em);

-- T34: SecretView (S=2): Grades = 12
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (34, N'Views', N'SecretView (S=2): Grades = 12', N'12', CAST((SELECT COUNT(*) FROM dbo.MLS_Grades_SecretView) AS NVARCHAR(40)), @em);

-- T35: SecretView (S=2): Attendance = 36
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (35, N'Views', N'SecretView (S=2): Attendance = 36', N'36', CAST((SELECT COUNT(*) FROM dbo.MLS_Attendance_SecretView) AS NVARCHAR(40)), @em);

-- T36: SecretView (S=2): Students = 6
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (36, N'Views', N'SecretView (S=2): Students = 6', N'6', CAST((SELECT COUNT(*) FROM dbo.MLS_Students_SecretView) AS NVARCHAR(40)), @em);

-- T37: SecretView (S=2): Users = 0 (Top Secret)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (37, N'Views', N'SecretView (S=2): Users = 0 (Top Secret)', N'0', CAST((SELECT COUNT(*) FROM dbo.MLS_Users_SecretView) AS NVARCHAR(40)), @em);

-- T38: TopSecretView (TS=3): Users = 10
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (38, N'Views', N'TopSecretView (TS=3): Users = 10', N'10', CAST((SELECT COUNT(*) FROM dbo.MLS_Users_TopSecretView) AS NVARCHAR(40)), @em);

-- T39: TopSecretView (TS=3): Grades = 12
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (39, N'Views', N'TopSecretView (TS=3): Grades = 12', N'12', CAST((SELECT COUNT(*) FROM dbo.MLS_Grades_TopSecretView) AS NVARCHAR(40)), @em);

-- T40: No Users view exposes PasswordHash
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (40, N'Views', N'No Users view exposes PasswordHash', N'0', CAST((SELECT COUNT(*) FROM sys.columns c JOIN sys.views v ON v.object_id = c.object_id WHERE v.name LIKE N'MLS[_]Users[_]%View' AND c.name = N'PasswordHash') AS NVARCHAR(40)), @em);


-- ----------------------------------------------------------------------------
-- 4. MLS inside the RBAC procedures - normal operation (as each role)
-- ----------------------------------------------------------------------------

-- T41: Student1 -> sp_Grades_View: published grades only
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rg;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rg;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (41, N'ThroughRBAC', N'Student1 -> sp_Grades_View: published grades only', N'ROWS=2', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T42: Student1 -> sp_Attendance_View: own attendance only
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ra;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ra;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (42, N'ThroughRBAC', N'Student1 -> sp_Attendance_View: own attendance only', N'ROWS=6', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T43: Student1 -> sp_Profile_View: own profile
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rp;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @rp EXEC dbo.sp_Profile_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rp;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (43, N'ThroughRBAC', N'Student1 -> sp_Profile_View: own profile', N'ROWS=1', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T44: Guest -> sp_Course_PublicInfo: 3 courses
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rc;
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY
    INSERT @rc EXEC dbo.sp_Course_PublicInfo @UserID = @guest;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rc;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (44, N'ThroughRBAC', N'Guest -> sp_Course_PublicInfo: 3 courses', N'ROWS=3', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T45: Admin -> sp_Users_Manage List: 10 users
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ru;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @ru EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'List';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ru;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (45, N'ThroughRBAC', N'Admin -> sp_Users_Manage List: 10 users', N'ROWS=10', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T46: Instructor -> sp_Grades_View: 12 grades of own courses
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rg;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @inst;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rg;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (46, N'ThroughRBAC', N'Instructor -> sp_Grades_View: 12 grades of own courses', N'ROWS=12', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T47: Instructor -> sp_Attendance_View: 36 rows
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ra;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @inst;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ra;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (47, N'ThroughRBAC', N'Instructor -> sp_Attendance_View: 36 rows', N'ROWS=36', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T48: TA -> sp_Attendance_View: only assigned courses 101+102 = 30 rows
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ra;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @ta;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ra;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (48, N'ThroughRBAC', N'TA -> sp_Attendance_View: only assigned courses 101+102 = 30 rows', N'ROWS=30', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T49: 5 RBAC read procedures read through the MLS views (Course_PublicInfo, Profile_View, Grades_View, Attendance_View, Users_Manage)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (49, N'ThroughRBAC', N'5 RBAC read procedures read through the MLS views (Course_PublicInfo, Profile_View, Grades_View, Attendance_View, Users_Manage)', N'5', CAST((SELECT COUNT(*) FROM sys.sql_modules m WHERE m.object_id IN (OBJECT_ID(N'dbo.sp_Course_PublicInfo'), OBJECT_ID(N'dbo.sp_Profile_View'), OBJECT_ID(N'dbo.sp_Grades_View'), OBJECT_ID(N'dbo.sp_Attendance_View'), OBJECT_ID(N'dbo.sp_Users_Manage')) AND m.definition LIKE N'%dbo.MLS[_]%View%') AS NVARCHAR(40)), @em);


-- ----------------------------------------------------------------------------
-- 5. No Read Up through RBAC procedures (temporary clearance changes, rolled back)
-- ----------------------------------------------------------------------------

-- T50: Student1 with clearance 1 -> sp_Grades_View (Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rg;
BEGIN TRAN;
UPDATE dbo.Users SET ClearanceLevel = 1 WHERE UserID = @s1;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rg;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (50, N'NoReadUp', N'Student1 with clearance 1 -> sp_Grades_View (Secret)', N'E52001', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T51: Student1 with clearance 1 -> sp_Attendance_View (Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ra;
BEGIN TRAN;
UPDATE dbo.Users SET ClearanceLevel = 1 WHERE UserID = @s1;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ra;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (51, N'NoReadUp', N'Student1 with clearance 1 -> sp_Attendance_View (Secret)', N'E52001', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T52: Student1 with clearance 1 -> sp_Profile_View (Confidential): still allowed
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rp;
BEGIN TRAN;
UPDATE dbo.Users SET ClearanceLevel = 1 WHERE UserID = @s1;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    INSERT @rp EXEC dbo.sp_Profile_View @UserID = @s1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rp;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (52, N'NoReadUp', N'Student1 with clearance 1 -> sp_Profile_View (Confidential): still allowed', N'ROWS=1', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T53: Admin with clearance 2 -> sp_Users_Manage List (Top Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @ru;
BEGIN TRAN;
UPDATE dbo.Users SET ClearanceLevel = 2 WHERE UserID = @admin;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @ru EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'List';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @ru;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (53, N'NoReadUp', N'Admin with clearance 2 -> sp_Users_Manage List (Top Secret)', N'E52001', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T54: Row-level: one grade row raised to Top Secret is hidden from Instructor (11 of 12)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rg;
BEGIN TRAN;
UPDATE dbo.Grades SET ClearanceLevel = 3 WHERE GradeID = 12;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @inst;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rg;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (54, N'NoReadUp', N'Row-level: one grade row raised to Top Secret is hidden from Instructor (11 of 12)', N'ROWS=11', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);

-- T55: Row-level: the same row is visible to Admin (clearance 3): 12 of 12
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
DELETE FROM @rg;
BEGIN TRAN;
UPDATE dbo.Grades SET ClearanceLevel = 3 WHERE GradeID = 12;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @n = COUNT(*) FROM @rg;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (55, N'NoReadUp', N'Row-level: the same row is visible to Admin (clearance 3): 12 of 12', N'ROWS=12', CASE WHEN @en IS NOT NULL THEN CONCAT(N'E', @en) ELSE CONCAT(N'ROWS=', @n) END, @em);


-- ----------------------------------------------------------------------------
-- 6. No Write Down (BONUS) through RBAC procedures (all inside BEGIN TRAN ... ROLLBACK)
-- ----------------------------------------------------------------------------

-- T56: Instructor edits OWN profile (Instructors = Confidential) - mode dependent
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (no data change needed)
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @inst, @FullName = N'Ahmed', @Email = N'ahmed@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (56, N'NoWriteDown', N'Instructor edits OWN profile (Instructors = Confidential) - mode dependent', @xInstProf, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T57: TA edits OWN profile (TAs = Confidential) - mode dependent
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (no data change needed)
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @ta, @FullName = N'Asser', @Email = N'asser@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (57, N'NoWriteDown', N'TA edits OWN profile (TAs = Confidential) - mode dependent', @xTAProf, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T58: Instructor enters grade in own course (Secret -> Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 81, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
SELECT @v = CAST(GradeValue AS NVARCHAR(40)) FROM dbo.Grades WHERE StudentID = 1001 AND CourseID = 101;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (58, N'NoWriteDown', N'Instructor enters grade in own course (Secret -> Secret)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (59, N'NoWriteDown', N'The allowed write really happened (value inside the transaction)', N'81.00', @v, @em);

-- T60: Admin (3) edits a grade (Secret) - mode dependent
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @GradeValue = 99, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (60, N'NoWriteDown', N'Admin (3) edits a grade (Secret) - mode dependent', @xAdmGr, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T61: TA records attendance in an assigned course (Secret -> Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @ta, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (61, N'NoWriteDown', N'TA records attendance in an assigned course (Secret -> Secret)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T62: Instructor records attendance in own course (Secret -> Secret)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (62, N'NoWriteDown', N'Instructor records attendance in own course (Secret -> Secret)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T63: Admin (3) records attendance (Secret) - mode dependent
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (63, N'NoWriteDown', N'Admin (3) records attendance (Secret) - mode dependent', @xAdmAtt, CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T64: Admin (3) sets a user's clearance (Users = Top Secret, same level)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (rolled back below)
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'SetClearance', @TargetUserID = @s2, @NewClearance = 2;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (64, N'NoWriteDown', N'Admin (3) sets a user''s clearance (Users = Top Secret, same level)', N'ALLOW', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T65: Grade 1001/101 is back to 80.00 after rollback (denied writes changed nothing)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (65, N'NoWriteDown', N'Grade 1001/101 is back to 80.00 after rollback (denied writes changed nothing)', N'80.00', CAST((SELECT CAST(GradeValue AS DECIMAL(5,2)) FROM dbo.Grades WHERE StudentID = 1001 AND CourseID = 101) AS NVARCHAR(40)), @em);

-- T66: Attendance row count is still 36 after rollbacks
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (66, N'NoWriteDown', N'Attendance row count is still 36 after rollbacks', N'36', CAST((SELECT COUNT(*) FROM dbo.Attendance) AS NVARCHAR(40)), @em);


-- ----------------------------------------------------------------------------
-- 7. RBAC regression - MLS must not weaken the existing role checks
-- ----------------------------------------------------------------------------

-- T67: Student -> sp_Grades_Edit stays denied by SQL Server
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (safety)
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @s1, @StudentID = 1001, @CourseID = 101, @GradeValue = 95;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (67, N'RBAC', N'Student -> sp_Grades_Edit stays denied by SQL Server', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T68: TA -> sp_Grades_View stays denied by SQL Server
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Grades_View @UserID = @ta;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (68, N'RBAC', N'TA -> sp_Grades_View stays denied by SQL Server', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T69: Guest -> sp_Profile_View stays denied by SQL Server
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY
    EXEC dbo.sp_Profile_View @UserID = @guest;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (69, N'RBAC', N'Guest -> sp_Profile_View stays denied by SQL Server', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T70: Student -> direct SELECT on dbo.Grades stays denied
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.Grades;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (70, N'RBAC', N'Student -> direct SELECT on dbo.Grades stays denied', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T71: Student connection sends Admin's UserID -> RBAC refuses (50001, not MLS)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    EXEC dbo.sp_Grades_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (71, N'RBAC', N'Student connection sends Admin''s UserID -> RBAC refuses (50001, not MLS)', N'E50001', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T72: TA edits attendance of unassigned course 103 -> RBAC refuses (50001)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (safety)
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @ta, @StudentID = 1001, @CourseID = 103, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (72, N'RBAC', N'TA edits attendance of unassigned course 103 -> RBAC refuses (50001)', N'E50001', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);


-- ----------------------------------------------------------------------------
-- 8. No privilege escalation through the new MLS objects
-- ----------------------------------------------------------------------------

-- T73: Student cannot EXEC sp_MLS_EnforceWriteTable directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @s1, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (73, N'NoEscalation', N'Student cannot EXEC sp_MLS_EnforceWriteTable directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T74: Guest cannot EXEC sp_MLS_EnforceReadTable directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceReadTable @guest, N'Courses';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (74, N'NoEscalation', N'Guest cannot EXEC sp_MLS_EnforceReadTable directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T75: Student cannot read MLS_Grades_TopSecretView directly (would show every grade)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.MLS_Grades_TopSecretView;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (75, N'NoEscalation', N'Student cannot read MLS_Grades_TopSecretView directly (would show every grade)', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T76: Instructor cannot read MLS_Users_TopSecretView directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.MLS_Users_TopSecretView;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (76, N'NoEscalation', N'Instructor cannot read MLS_Users_TopSecretView directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T77: Guest cannot read MLS_Courses_PublicView directly (only procedures may)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.MLS_Courses_PublicView;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (77, N'NoEscalation', N'Guest cannot read MLS_Courses_PublicView directly (only procedures may)', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T78: TA cannot SELECT dbo.Students directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.Students;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (78, N'NoEscalation', N'TA cannot SELECT dbo.Students directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T79: Guest cannot SELECT dbo.Courses directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY
    SELECT @n = COUNT(*) FROM dbo.Courses;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (79, N'NoEscalation', N'Guest cannot SELECT dbo.Courses directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T80: TA cannot INSERT into dbo.Attendance directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (safety)
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    INSERT dbo.Attendance (StudentID, CourseID, Status, DateRecorded, ClearanceLevel) VALUES (1001, 101, 1, GETDATE(), 2);
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (80, N'NoEscalation', N'TA cannot INSERT into dbo.Attendance directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T81: Instructor cannot UPDATE dbo.Grades directly
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (safety)
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    UPDATE dbo.Grades SET GradeValue = 100 WHERE GradeID = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (81, N'NoEscalation', N'Instructor cannot UPDATE dbo.Grades directly', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);

-- T82: Admin cannot DELETE from dbo.Users directly (only through sp_Users_Manage)
SET @en = NULL; SET @em = NULL; SET @n = NULL; SET @v = NULL;
BEGIN TRAN;
-- (safety)
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    DELETE FROM dbo.Users WHERE UserID = @s2;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (82, N'NoEscalation', N'Admin cannot DELETE from dbo.Users directly (only through sp_Users_Manage)', N'E229', CASE WHEN @en IS NULL THEN N'ALLOW' ELSE CONCAT(N'E', @en) END, @em);


-- ----------------------------------------------------------------------------
-- 9. Permission metadata (SQL Server catalog) - MLS scripts changed nothing in GRANT/DENY
-- ----------------------------------------------------------------------------

SET @em = NULL;
-- T83: No GRANT/WITH GRANT on any MLS object for the 5 application roles
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (83, N'Permissions', N'No GRANT/WITH GRANT on any MLS object for the 5 application roles', N'0', CAST((SELECT COUNT(*) FROM sys.database_permissions p JOIN sys.objects o ON o.object_id = p.major_id AND p.class = 1 WHERE (o.name LIKE N'%MLS%') AND p.state IN ('G','W') AND p.grantee_principal_id IN (SELECT principal_id FROM sys.database_principals WHERE name IN (N'SRMS_Admin', N'SRMS_Instructor', N'SRMS_TA', N'SRMS_Student', N'SRMS_Guest'))) AS NVARCHAR(40)), @em);

-- T84: No schema-level GRANT to the 5 roles (would expose every procedure)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (84, N'Permissions', N'No schema-level GRANT to the 5 roles (would expose every procedure)', N'0', CAST((SELECT COUNT(*) FROM sys.database_permissions p WHERE p.class = 3 AND p.state IN ('G','W') AND p.grantee_principal_id IN (SELECT principal_id FROM sys.database_principals WHERE name IN (N'SRMS_Admin', N'SRMS_Instructor', N'SRMS_TA', N'SRMS_Student', N'SRMS_Guest'))) AS NVARCHAR(40)), @em);

-- T85: RBAC schema DENY intact: 5 roles x (SELECT, INSERT, UPDATE, DELETE) = 20
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (85, N'Permissions', N'RBAC schema DENY intact: 5 roles x (SELECT, INSERT, UPDATE, DELETE) = 20', N'20', CAST((SELECT COUNT(*) FROM sys.database_permissions p WHERE p.class = 3 AND p.state = 'D' AND p.permission_name IN ('SELECT','INSERT','UPDATE','DELETE') AND p.grantee_principal_id IN (SELECT principal_id FROM sys.database_principals WHERE name IN (N'SRMS_Admin', N'SRMS_Instructor', N'SRMS_TA', N'SRMS_Student', N'SRMS_Guest'))) AS NVARCHAR(40)), @em);

-- T86: None of the u_SRMS_* users is a member of db_owner / db_datareader / db_datawriter
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (86, N'Permissions', N'None of the u_SRMS_* users is a member of db_owner / db_datareader / db_datawriter', N'0', CAST((SELECT COUNT(*) FROM sys.database_role_members rm JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id WHERE m.name LIKE N'u[_]SRMS[_]%' AND r.name IN (N'db_owner', N'db_datareader', N'db_datawriter', N'db_ddladmin', N'db_securityadmin')) AS NVARCHAR(40)), @em);

-- T87: Each u_SRMS_* user is in exactly one SRMS_* role (5 memberships)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (87, N'Permissions', N'Each u_SRMS_* user is in exactly one SRMS_* role (5 memberships)', N'5', CAST((SELECT COUNT(*) FROM sys.database_role_members rm JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id WHERE m.name LIKE N'u[_]SRMS[_]%' AND r.name LIKE N'SRMS[_]%') AS NVARCHAR(40)), @em);

-- T88: Explicit DENY SELECT on the 28 views for the 5 roles (defence in depth) = 140
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (88, N'Permissions', N'Explicit DENY SELECT on the 28 views for the 5 roles (defence in depth) = 140', N'140', CAST((SELECT COUNT(*) FROM sys.database_permissions p JOIN sys.views v ON v.object_id = p.major_id AND p.class = 1 WHERE v.name LIKE N'MLS[_]%View' AND p.permission_name = N'SELECT' AND p.state = 'D' AND p.grantee_principal_id IN (SELECT principal_id FROM sys.database_principals WHERE name IN (N'SRMS_Admin', N'SRMS_Instructor', N'SRMS_TA', N'SRMS_Student', N'SRMS_Guest'))) AS NVARCHAR(40)), @em);

-- T89: Mode and grants are consistent (OFF = 4 write-down grants present, ON = all 4 revoked)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (89, N'Permissions', N'Mode and grants are consistent (OFF = 4 write-down grants present, ON = all 4 revoked)', N'CONSISTENT', CAST((SELECT CASE WHEN (@nwdOn = 0 AND @gAdmGr + @gAdmAtt + @gInstPr + @gTAPr = 4) OR (@nwdOn = 1 AND @gAdmGr + @gAdmAtt + @gInstPr + @gTAPr = 0) THEN N'CONSISTENT' ELSE N'MIXED' END) AS NVARCHAR(40)), @em);


-- ----------------------------------------------------------------------------
-- 10. Clearance / classification data checks
-- ----------------------------------------------------------------------------

-- T90: Every user has the expected seed clearance (Admin 3, Instructor/TA/Student 2, Guest 0)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (90, N'Data', N'Every user has the expected seed clearance (Admin 3, Instructor/TA/Student 2, Guest 0)', N'0', CAST((SELECT COUNT(*) FROM dbo.Users WHERE NOT ((Role = N'Admin' AND ClearanceLevel = 3) OR (Role = N'Guest' AND ClearanceLevel = 0) OR (Role IN (N'Instructor', N'TA', N'Student') AND ClearanceLevel = 2))) AS NVARCHAR(40)), @em);

-- T91: All 7 tables are present in TableClassification
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (91, N'Data', N'All 7 tables are present in TableClassification', N'7', CAST((SELECT COUNT(*) FROM dbo.TableClassification) AS NVARCHAR(40)), @em);

-- T92: No row is classified below its table's classification
-- Users is excluded because ClearanceLevel represents user clearance,
-- not the classification of the Users table data.
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (
    92,
    N'Data',
    N'No row is classified below its table''s classification (excluding Users)',
    N'0',
    CAST((
        (SELECT COUNT(*) FROM dbo.Students
         WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'Students'))
        + (SELECT COUNT(*) FROM dbo.Instructors
           WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'Instructors'))
        + (SELECT COUNT(*) FROM dbo.TAs
           WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'TAs'))
        + (SELECT COUNT(*) FROM dbo.Courses
           WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'Courses'))
        + (SELECT COUNT(*) FROM dbo.Grades
           WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'Grades'))
        + (SELECT COUNT(*) FROM dbo.Attendance
           WHERE ClearanceLevel < dbo.fn_MLS_TableLevel(N'Attendance'))
    ) AS NVARCHAR(40)),
    @em
);

-- T93: Audit log recorded the denied attempts (committed tests of section 2)
SET @em = NULL;
INSERT #T (TestNo, Area, Description, Expected, Actual, Detail)
VALUES (93, N'Data', N'Audit log recorded the denied attempts (committed tests of section 2)', N'YES', CAST((SELECT CASE WHEN COUNT(*) > 0 THEN N'YES' ELSE N'NO' END FROM dbo.MLS_AuditLog WHERE Allowed = 0) AS NVARCHAR(40)), @em);


-- ---------------------------------------------------------------------------
-- RESULTS
-- ---------------------------------------------------------------------------
SELECT TestNo, Area, Description, Expected, Actual, Result, Detail
FROM   #T
ORDER  BY TestNo;

SELECT Result, COUNT(*) AS Total FROM #T GROUP BY Result;
SELECT *
FROM #T
WHERE Result = 'FAIL';

-- last MLS decisions (screenshot for the report)
SELECT TOP (20) LogID, UserID, UserClearance, Operation, ObjectName, ObjectLevel, Allowed, LogDate
FROM   dbo.MLS_AuditLog
ORDER  BY LogID DESC;

DROP TABLE #T;
GO
