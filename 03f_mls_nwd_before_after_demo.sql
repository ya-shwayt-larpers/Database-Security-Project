USE SRMS_DB;
GO
-- PART 1: DEMO SETUP - the system starts in PERMISSION MATRIX MODE
-- Owner: Janna
-- Run order: 01 -> 02_rbac -> 99_seed -> 03_mls -> 03b -> this file (Ctrl+A, then Execute, ONE batch).
-- Everything that writes data runs inside BEGIN TRAN ... ROLLBACK: no data is changed.
-- What changes permanently: the 4 EXECUTE grants and the No Write Down switch (see PART 4 / PART 8).
-- This file leaves the system with No Write Down ON. To go back to the matrix: run 03e_mls_nwd_restore.sql.
SET NOCOUNT ON;

PRINT '============================================================';
PRINT 'MLS - NO WRITE DOWN: BEFORE / AFTER';
PRINT '============================================================';
PRINT '';

DECLARE @admin INT = (SELECT UserID FROM dbo.Users WHERE Username = N'admin1');
DECLARE @inst  INT = (SELECT UserID FROM dbo.Users WHERE Username = N'instructor1');
DECLARE @ta    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'ta1');
DECLARE @s2    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'student2');

IF @admin IS NULL OR @inst IS NULL OR @ta IS NULL OR @s2 IS NULL
    THROW 52920, N'Seed users not found. Run 01_schema, 02_rbac, 99_seed_data first.', 1;
IF OBJECT_ID(N'dbo.MLS_Config', N'U') IS NULL
   OR CHARINDEX(N'sp_MLS_Enforce', OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_Grades_Edit'))) = 0
    THROW 52921, N'Run 03_mls.sql and 03b_mls_rbac_integration.sql first.', 1;

DECLARE @en INT, @em NVARCHAR(400), @res NVARCHAR(60);
DECLARE @rg TABLE (GradeID INT, StudentID INT, CourseID INT, GradeValue DECIMAL(5,2), DateEntered DATETIME, Published BIT);
DECLARE @ra TABLE (AttendanceID INT, StudentID INT, CourseID INT, Status BIT, DateRecorded DATETIME);

-- Put the system in matrix mode (same four GRANTs as 02_rbac.sql section 7.2, switch OFF)
GRANT EXECUTE ON dbo.sp_Grades_Edit     TO SRMS_Admin;
GRANT EXECUTE ON dbo.sp_Attendance_Edit TO SRMS_Admin;
GRANT EXECUTE ON dbo.sp_Profile_Edit    TO SRMS_Instructor;
GRANT EXECUTE ON dbo.sp_Profile_Edit    TO SRMS_TA;
UPDATE dbo.MLS_Config SET SettingValue = N'OFF' WHERE SettingName = N'NoWriteDown';

IF OBJECT_ID(N'tempdb..#Demo') IS NOT NULL DROP TABLE #Demo;
CREATE TABLE #Demo (
    OpNo          INT           NOT NULL PRIMARY KEY,
    Who           NVARCHAR(30)  NOT NULL,
    Operation     NVARCHAR(120) NOT NULL,
    ExpectedAfter NVARCHAR(10)  NOT NULL,
    BeforeResult  NVARCHAR(60)  NULL,
    AfterResult   NVARCHAR(60)  NULL,
    AfterDetail   NVARCHAR(400) NULL,
    Verdict AS (CASE WHEN BeforeResult = N'SUCCESS'
                      AND LEFT(AfterResult, LEN(ExpectedAfter)) = ExpectedAfter THEN N'PASS' ELSE N'FAIL' END)
);
INSERT #Demo (OpNo, Who, Operation, ExpectedAfter) VALUES
    (1, N'Admin (3)', N'Edit a grade - Grades is Secret (2)', N'BLOCKED'),
    (2, N'Admin (3)', N'Record attendance - Attendance is Secret (2)', N'BLOCKED'),
    (3, N'Instructor (2)', N'Edit OWN profile - Instructors is Confidential (1)', N'BLOCKED'),
    (4, N'TA (2)', N'Edit OWN profile - TAs is Confidential (1)', N'BLOCKED'),
    (5, N'Instructor (2)', N'Enter a grade in own course - Secret (2), same level', N'SUCCESS'),
    (6, N'Instructor (2)', N'Record attendance in own course - Secret (2), same level', N'SUCCESS'),
    (7, N'TA (2)', N'Record attendance in an assigned course - same level', N'SUCCESS'),
    (8, N'Admin (3)', N'Set a user''s clearance - Users is Top Secret (3), same level', N'SUCCESS'),
    (9, N'Admin (3)', N'View grades - reading DOWN is allowed', N'SUCCESS'),
    (10, N'Admin (3)', N'View attendance - reading DOWN is allowed', N'SUCCESS');
PRINT '--- State at the start of the demo ---';
SELECT SettingName, SettingValue FROM dbo.MLS_Config;
SELECT OBJECT_NAME(p.major_id) AS ProcName, r.name AS RoleName, p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals  r ON r.principal_id = p.grantee_principal_id
WHERE  p.class = 1 AND p.permission_name = N'EXECUTE'
  AND  OBJECT_NAME(p.major_id) IN (N'sp_Grades_Edit', N'sp_Attendance_Edit', N'sp_Profile_Edit')
  AND  r.name LIKE N'SRMS[_]%'
ORDER BY ProcName, RoleName;
PRINT '';

-- 
-- PART 2: STEP 1 - BEFORE No Write Down (users act exactly as the Permission Matrix says)
-- 
PRINT '============================================================';
PRINT 'STEP 1: BEFORE - Permission Matrix mode (No Write Down is OFF)';
PRINT '============================================================';
-- Op 1: Admin (3) - Edit a grade - Grades is Secret (2)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @GradeValue = 99, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 1;
PRINT CONCAT(N'  [BEFORE] Admin (3) - Edit a grade - Grades is Secret (2)  ->  ', @res);
-- Op 2: Admin (3) - Record attendance - Attendance is Secret (2)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 2;
PRINT CONCAT(N'  [BEFORE] Admin (3) - Record attendance - Attendance is Secret (2)  ->  ', @res);
-- Op 3: Instructor (2) - Edit OWN profile - Instructors is Confidential (1)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @inst, @FullName = N'Ahmed', @Email = N'ahmed@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 3;
PRINT CONCAT(N'  [BEFORE] Instructor (2) - Edit OWN profile - Instructors is Confidential (1)  ->  ', @res);
-- Op 4: TA (2) - Edit OWN profile - TAs is Confidential (1)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @ta, @FullName = N'Asser', @Email = N'asser@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 4;
PRINT CONCAT(N'  [BEFORE] TA (2) - Edit OWN profile - TAs is Confidential (1)  ->  ', @res);
-- Op 5: Instructor (2) - Enter a grade in own course - Secret (2), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 81, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 5;
PRINT CONCAT(N'  [BEFORE] Instructor (2) - Enter a grade in own course - Secret (2), same level  ->  ', @res);
-- Op 6: Instructor (2) - Record attendance in own course - Secret (2), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 6;
PRINT CONCAT(N'  [BEFORE] Instructor (2) - Record attendance in own course - Secret (2), same level  ->  ', @res);
-- Op 7: TA (2) - Record attendance in an assigned course - same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @ta, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 7;
PRINT CONCAT(N'  [BEFORE] TA (2) - Record attendance in an assigned course - same level  ->  ', @res);
-- Op 8: Admin (3) - Set a user's clearance - Users is Top Secret (3), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'SetClearance', @TargetUserID = @s2, @NewClearance = 2;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 8;
PRINT CONCAT(N'  [BEFORE] Admin (3) - Set a user''s clearance - Users is Top Secret (3), same level  ->  ', @res);
-- Op 9: Admin (3) - View grades - reading DOWN is allowed
SET @en = NULL; SET @em = NULL;
DELETE FROM @rg;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 9;
PRINT CONCAT(N'  [BEFORE] Admin (3) - View grades - reading DOWN is allowed  ->  ', @res);
-- Op 10: Admin (3) - View attendance - reading DOWN is allowed
SET @en = NULL; SET @em = NULL;
DELETE FROM @ra;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET BeforeResult = @res WHERE OpNo = 10;
PRINT CONCAT(N'  [BEFORE] Admin (3) - View attendance - reading DOWN is allowed  ->  ', @res);
PRINT '';

-- 
-- PART 3: STEP 2 - WHICH PAIRS WRITE DOWN?
-- 
PRINT '============================================================';
PRINT 'STEP 2: Which (procedure, role) pairs write DOWN?';
PRINT 'Rule: a user may NOT write into an object classified LOWER than his clearance';
PRINT '============================================================';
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
-- PART 4: STEP 3 - APPLY NO WRITE DOWN (REVOKE the write-down pairs + switch ON)
-- 
PRINT '============================================================';
PRINT 'STEP 3: Apply No Write Down  (REVOKE EXECUTE + procedure-level check ON)';
PRINT '============================================================';
REVOKE EXECUTE ON dbo.sp_Grades_Edit     FROM SRMS_Admin;        -- Admin (3)      -> Grades      (Secret 2)
REVOKE EXECUTE ON dbo.sp_Attendance_Edit FROM SRMS_Admin;        -- Admin (3)      -> Attendance  (Secret 2)
REVOKE EXECUTE ON dbo.sp_Profile_Edit    FROM SRMS_Instructor;   -- Instructor (2) -> Instructors (Confidential 1)
REVOKE EXECUTE ON dbo.sp_Profile_Edit    FROM SRMS_TA;           -- TA (2)         -> TAs         (Confidential 1)

UPDATE dbo.MLS_Config SET SettingValue = N'ON' WHERE SettingName = N'NoWriteDown';

PRINT '--- EXECUTE permissions AFTER the REVOKE ---';
SELECT OBJECT_NAME(p.major_id) AS ProcName, r.name AS RoleName, p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals  r ON r.principal_id = p.grantee_principal_id
WHERE  p.class = 1 AND p.permission_name = N'EXECUTE'
  AND  OBJECT_NAME(p.major_id) IN (N'sp_Grades_Edit', N'sp_Attendance_Edit', N'sp_Profile_Edit')
  AND  r.name LIKE N'SRMS[_]%'
ORDER BY ProcName, RoleName;
SELECT SettingName, SettingValue FROM dbo.MLS_Config;
PRINT '';

-- 
-- PART 5: STEP 4 - AFTER No Write Down (the same operations, same users)
-- 
PRINT '============================================================';
PRINT 'STEP 4: AFTER - No Write Down is ON';
PRINT '============================================================';
-- Op 1: Admin (3) - Edit a grade - Grades is Secret (2)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @GradeValue = 99, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 1;
PRINT CONCAT(N'  [AFTER ] Admin (3) - Edit a grade - Grades is Secret (2)  ->  ', @res);
-- Op 2: Admin (3) - Record attendance - Attendance is Secret (2)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @admin, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 2;
PRINT CONCAT(N'  [AFTER ] Admin (3) - Record attendance - Attendance is Secret (2)  ->  ', @res);
-- Op 3: Instructor (2) - Edit OWN profile - Instructors is Confidential (1)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @inst, @FullName = N'Ahmed', @Email = N'ahmed@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 3;
PRINT CONCAT(N'  [AFTER ] Instructor (2) - Edit OWN profile - Instructors is Confidential (1)  ->  ', @res);
-- Op 4: TA (2) - Edit OWN profile - TAs is Confidential (1)
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Profile_Edit @UserID = @ta, @FullName = N'Asser', @Email = N'asser@srms.test';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 4;
PRINT CONCAT(N'  [AFTER ] TA (2) - Edit OWN profile - TAs is Confidential (1)  ->  ', @res);
-- Op 5: Instructor (2) - Enter a grade in own course - Secret (2), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 81, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 5;
PRINT CONCAT(N'  [AFTER ] Instructor (2) - Enter a grade in own course - Secret (2), same level  ->  ', @res);
-- Op 6: Instructor (2) - Record attendance in own course - Secret (2), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 6;
PRINT CONCAT(N'  [AFTER ] Instructor (2) - Record attendance in own course - Secret (2), same level  ->  ', @res);
-- Op 7: TA (2) - Record attendance in an assigned course - same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY
    EXEC dbo.sp_Attendance_Edit @UserID = @ta, @StudentID = 1001, @CourseID = 101, @Status = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 7;
PRINT CONCAT(N'  [AFTER ] TA (2) - Record attendance in an assigned course - same level  ->  ', @res);
-- Op 8: Admin (3) - Set a user's clearance - Users is Top Secret (3), same level
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'SetClearance', @TargetUserID = @s2, @NewClearance = 2;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 8;
PRINT CONCAT(N'  [AFTER ] Admin (3) - Set a user''s clearance - Users is Top Secret (3), same level  ->  ', @res);
-- Op 9: Admin (3) - View grades - reading DOWN is allowed
SET @en = NULL; SET @em = NULL;
DELETE FROM @rg;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @rg EXEC dbo.sp_Grades_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 9;
PRINT CONCAT(N'  [AFTER ] Admin (3) - View grades - reading DOWN is allowed  ->  ', @res);
-- Op 10: Admin (3) - View attendance - reading DOWN is allowed
SET @en = NULL; SET @em = NULL;
DELETE FROM @ra;
BEGIN TRAN;
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY
    INSERT @ra EXEC dbo.sp_Attendance_View @UserID = @admin;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
SET @res = CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END;
UPDATE #Demo SET AfterResult = @res, AfterDetail = @em WHERE OpNo = 10;
PRINT CONCAT(N'  [AFTER ] Admin (3) - View attendance - reading DOWN is allowed  ->  ', @res);
PRINT '';

-- 
-- PART 6: STEP 5 - BEFORE vs AFTER
-- 
PRINT '============================================================';
PRINT 'STEP 5: BEFORE vs AFTER (Verdict = PASS when: BEFORE succeeded and AFTER behaved as expected)';
PRINT '============================================================';
SELECT OpNo, Who, Operation, BeforeResult, ExpectedAfter, AfterResult, Verdict, AfterDetail
FROM   #Demo
ORDER  BY OpNo;
SELECT Verdict, COUNT(*) AS Total FROM #Demo GROUP BY Verdict;
PRINT '';

-- 
-- PART 7: STEP 6 - THE SECOND LAYER: the check inside the procedures (error 52002)
--   Layer 1 (REVOKE)    works per ROLE      -> SQL Server error 229
--   Layer 2 (procedure) works per USER      -> MLS error 52002 (also catches a user whose clearance changed)
-- 
PRINT '============================================================';
PRINT 'STEP 6: Procedure-level No Write Down (error 52002)';
PRINT '============================================================';
IF OBJECT_ID(N'tempdb..#Layer2') IS NOT NULL DROP TABLE #Layer2;
CREATE TABLE #Layer2 (CaseNo INT PRIMARY KEY, Description NVARCHAR(150), Expected NVARCHAR(30), Actual NVARCHAR(60) NULL, Detail NVARCHAR(400) NULL,
                      Verdict AS (CASE WHEN LEFT(Actual, LEN(Expected)) = Expected THEN N'PASS' ELSE N'FAIL' END));
-- Case 1: Admin (3) writes Grades (Secret 2)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @admin, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (1, N'Admin (3) writes Grades (Secret 2)', N'BLOCKED', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 2: Instructor (2) writes Courses (Unclassified 0)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Courses';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (2, N'Instructor (2) writes Courses (Unclassified 0)', N'BLOCKED', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 3: Instructor (2) writes Students (Confidential 1)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Students';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (3, N'Instructor (2) writes Students (Confidential 1)', N'BLOCKED', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 4: TA (2) writes Students (Confidential 1)
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @ta, N'Students';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (4, N'TA (2) writes Students (Confidential 1)', N'BLOCKED', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 5: Instructor (2) writes Grades (Secret 2) - same level
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Grades';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (5, N'Instructor (2) writes Grades (Secret 2) - same level', N'SUCCESS', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 6: Instructor (2) writes Users (Top Secret 3) - write UP is allowed by Bell-LaPadula
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    EXEC dbo.sp_MLS_EnforceWriteTable @inst, N'Users';
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (6, N'Instructor (2) writes Users (Top Secret 3) - write UP is allowed by Bell-LaPadula', N'SUCCESS', CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);
-- Case 7: the instructor's GRANT still exists, but his clearance was raised to 3 (temporary, rolled back):
--         layer 1 lets him in, layer 2 stops him.
SET @en = NULL; SET @em = NULL;
BEGIN TRAN;
UPDATE dbo.Users SET ClearanceLevel = 3 WHERE UserID = @inst;
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY
    EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 81, @Published = 1;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
REVERT;
ROLLBACK;
INSERT #Layer2 (CaseNo, Description, Expected, Actual, Detail)
VALUES (7, N'Instructor with clearance raised to 3 edits a grade (Secret 2) through sp_Grades_Edit', N'BLOCKED (error 52002)',
        CASE WHEN @en IS NULL THEN N'SUCCESS' ELSE CONCAT(N'BLOCKED (error ', @en, N')') END, @em);

SELECT CaseNo, Description, Expected, Actual, Verdict, Detail FROM #Layer2 ORDER BY CaseNo;
SELECT Verdict, COUNT(*) AS Total FROM #Layer2 GROUP BY Verdict;
PRINT '';

-- last MLS decisions (screenshot for the report)
SELECT TOP (15) LogID, UserID, UserClearance, Operation, ObjectName, ObjectLevel, Allowed, LogDate
FROM   dbo.MLS_AuditLog
ORDER  BY LogID DESC;

-- 
-- PART 8: END STATE
-- 
PRINT '============================================================';
PRINT 'END STATE: No Write Down is ON (4 EXECUTE grants revoked + procedure-level check).';
PRINT 'To return to Permission Matrix mode run 03e_mls_nwd_restore.sql';
PRINT '============================================================';

DROP TABLE #Layer2;
DROP TABLE #Demo;
GO
