USE SRMS_DB;
GO
-- PART 1: CLASSIFICATION VIEWS FOR DIFFERENT CLEARANCE LEVELS       (approach of Week 10 - Section 8)
-- Owner: Janna
-- Run order: 01 -> 02_rbac -> 99_seed -> 03_mls -> 03a (this file) -> 03b
--
-- Level map (project):  0 = U (Guest)   1 = C   2 = S (Instructor / TA / Student)   3 = TS (Admin)
-- Same idea as PublicView / ConfidentialView / SecretView / TopSecretView in Section 8, one set per table:
--     MLS_<Table>_PublicView, MLS_<Table>_ConfidentialView, MLS_<Table>_SecretView, MLS_<Table>_TopSecretView
-- A row is visible in the view of level L only if
--     the ROW classification   (<Table>.ClearanceLevel)               <= L   and
--     the TABLE classification (dbo.TableClassification, via dbo.fn_MLS_TableLevel) <= L      -> No Read Up
-- Differences from Section 8 (on purpose):
--   * No CASE masking of single attributes: the SRMS schema classifies whole rows (ClearanceLevel),
--     it has no per-attribute C_<column> columns.
--   * CREATE OR ALTER VIEW instead of DROP VIEW + CREATE VIEW (re-runnable, nothing is dropped).
--   * dbo.Users views never expose PasswordHash.
-- The application roles have DENY SELECT on SCHEMA::dbo (02_rbac.sql), so these views are read only
-- from inside the RBAC procedures (03b), never directly by a login.

IF OBJECT_ID(N'dbo.fn_MLS_TableLevel', N'FN') IS NULL OR OBJECT_ID(N'dbo.TableClassification', N'U') IS NULL
    THROW 52930, N'Run 01_schema.sql and 03_mls.sql first.', 1;
GO

PRINT '============================================================';
PRINT 'CREATING CLASSIFICATION VIEWS FOR DIFFERENT CLEARANCE LEVELS';
PRINT '============================================================';
PRINT '';
GO

-- 
-- PART 2: STUDENTS  (table classification: Confidential)
-- 

PRINT '--- Students ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Students
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Students_PublicView AS
SELECT
    s.StudentID,
    s.FullName,
    s.Email,
    s.Phone,
    s.DOB,
    s.Department,
    s.ClearanceLevel
FROM dbo.Students AS s
WHERE s.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Students') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Students_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Students
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Students_ConfidentialView AS
SELECT
    s.StudentID,
    s.FullName,
    s.Email,
    s.Phone,
    s.DOB,
    s.Department,
    s.ClearanceLevel
FROM dbo.Students AS s
WHERE s.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Students') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Students_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Students
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Students_SecretView AS
SELECT
    s.StudentID,
    s.FullName,
    s.Email,
    s.Phone,
    s.DOB,
    s.Department,
    s.ClearanceLevel
FROM dbo.Students AS s
WHERE s.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Students') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Students_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Students
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Students_TopSecretView AS
SELECT
    s.StudentID,
    s.FullName,
    s.Email,
    s.Phone,
    s.DOB,
    s.Department,
    s.ClearanceLevel
FROM dbo.Students AS s
WHERE s.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Students') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Students_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 3: INSTRUCTORS  (table classification: Confidential)
-- 

PRINT '--- Instructors ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Instructors
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Instructors_PublicView AS
SELECT
    i.InstructorID,
    i.FullName,
    i.Email,
    i.ClearanceLevel
FROM dbo.Instructors AS i
WHERE i.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Instructors') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Instructors_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Instructors
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Instructors_ConfidentialView AS
SELECT
    i.InstructorID,
    i.FullName,
    i.Email,
    i.ClearanceLevel
FROM dbo.Instructors AS i
WHERE i.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Instructors') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Instructors_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Instructors
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Instructors_SecretView AS
SELECT
    i.InstructorID,
    i.FullName,
    i.Email,
    i.ClearanceLevel
FROM dbo.Instructors AS i
WHERE i.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Instructors') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Instructors_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Instructors
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Instructors_TopSecretView AS
SELECT
    i.InstructorID,
    i.FullName,
    i.Email,
    i.ClearanceLevel
FROM dbo.Instructors AS i
WHERE i.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Instructors') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Instructors_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 4: TAS  (table classification: Confidential)
-- 

PRINT '--- TAs ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  TAs
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_TAs_PublicView AS
SELECT
    t.TAID,
    t.FullName,
    t.Email,
    t.ClearanceLevel
FROM dbo.TAs AS t
WHERE t.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'TAs') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_TAs_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  TAs
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_TAs_ConfidentialView AS
SELECT
    t.TAID,
    t.FullName,
    t.Email,
    t.ClearanceLevel
FROM dbo.TAs AS t
WHERE t.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'TAs') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_TAs_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  TAs
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_TAs_SecretView AS
SELECT
    t.TAID,
    t.FullName,
    t.Email,
    t.ClearanceLevel
FROM dbo.TAs AS t
WHERE t.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'TAs') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_TAs_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  TAs
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_TAs_TopSecretView AS
SELECT
    t.TAID,
    t.FullName,
    t.Email,
    t.ClearanceLevel
FROM dbo.TAs AS t
WHERE t.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'TAs') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_TAs_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 5: COURSES  (table classification: Unclassified)
-- 

PRINT '--- Courses ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Courses
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Courses_PublicView AS
SELECT
    c.CourseID,
    c.CourseName,
    c.Description,
    c.PublicInfo,
    c.InstructorID,
    c.ClearanceLevel
FROM dbo.Courses AS c
WHERE c.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Courses') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Courses_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Courses
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Courses_ConfidentialView AS
SELECT
    c.CourseID,
    c.CourseName,
    c.Description,
    c.PublicInfo,
    c.InstructorID,
    c.ClearanceLevel
FROM dbo.Courses AS c
WHERE c.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Courses') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Courses_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Courses
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Courses_SecretView AS
SELECT
    c.CourseID,
    c.CourseName,
    c.Description,
    c.PublicInfo,
    c.InstructorID,
    c.ClearanceLevel
FROM dbo.Courses AS c
WHERE c.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Courses') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Courses_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Courses
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Courses_TopSecretView AS
SELECT
    c.CourseID,
    c.CourseName,
    c.Description,
    c.PublicInfo,
    c.InstructorID,
    c.ClearanceLevel
FROM dbo.Courses AS c
WHERE c.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Courses') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Courses_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 6: GRADES  (table classification: Secret)
-- 

PRINT '--- Grades ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Grades
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Grades_PublicView AS
SELECT
    g.GradeID,
    g.StudentID,
    g.CourseID,
    g.GradeValue,
    g.DateEntered,
    g.Published,
    g.ClearanceLevel
FROM dbo.Grades AS g
WHERE g.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Grades') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Grades_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Grades
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Grades_ConfidentialView AS
SELECT
    g.GradeID,
    g.StudentID,
    g.CourseID,
    g.GradeValue,
    g.DateEntered,
    g.Published,
    g.ClearanceLevel
FROM dbo.Grades AS g
WHERE g.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Grades') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Grades_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Grades
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Grades_SecretView AS
SELECT
    g.GradeID,
    g.StudentID,
    g.CourseID,
    g.GradeValue,
    g.DateEntered,
    g.Published,
    g.ClearanceLevel
FROM dbo.Grades AS g
WHERE g.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Grades') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Grades_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Grades
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Grades_TopSecretView AS
SELECT
    g.GradeID,
    g.StudentID,
    g.CourseID,
    g.GradeValue,
    g.DateEntered,
    g.Published,
    g.ClearanceLevel
FROM dbo.Grades AS g
WHERE g.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Grades') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Grades_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 7: ATTENDANCE  (table classification: Secret)
-- 

PRINT '--- Attendance ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Attendance
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Attendance_PublicView AS
SELECT
    a.AttendanceID,
    a.StudentID,
    a.CourseID,
    a.Status,
    a.DateRecorded,
    a.ClearanceLevel
FROM dbo.Attendance AS a
WHERE a.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Attendance') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Attendance_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Attendance
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Attendance_ConfidentialView AS
SELECT
    a.AttendanceID,
    a.StudentID,
    a.CourseID,
    a.Status,
    a.DateRecorded,
    a.ClearanceLevel
FROM dbo.Attendance AS a
WHERE a.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Attendance') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Attendance_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Attendance
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Attendance_SecretView AS
SELECT
    a.AttendanceID,
    a.StudentID,
    a.CourseID,
    a.Status,
    a.DateRecorded,
    a.ClearanceLevel
FROM dbo.Attendance AS a
WHERE a.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Attendance') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Attendance_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Attendance
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Attendance_TopSecretView AS
SELECT
    a.AttendanceID,
    a.StudentID,
    a.CourseID,
    a.Status,
    a.DateRecorded,
    a.ClearanceLevel
FROM dbo.Attendance AS a
WHERE a.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Attendance') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Attendance_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

-- 
-- PART 8: USERS  (table classification: Top Secret)
-- 

PRINT '--- Users ---';
GO

-- ----------------------------------------------------------------------------
-- VIEW 1: PUBLIC VIEW (Clearance Level: U = 0)  -  Users
-- User sees only rows classified U or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Users_PublicView AS
SELECT
    u.UserID,
    u.Username,
    u.Role,
    u.ClearanceLevel,
    u.StudentID,
    u.InstructorID,
    u.TAID
FROM dbo.Users AS u
WHERE u.ClearanceLevel <= 0                                   -- row classification  <= U
  AND dbo.fn_MLS_TableLevel(N'Users') <= 0;   -- table classification <= U
GO

PRINT 'Created: MLS_Users_PublicView (for Unclassified users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 2: CONFIDENTIAL VIEW (Clearance Level: C = 1)  -  Users
-- User sees only rows classified C or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Users_ConfidentialView AS
SELECT
    u.UserID,
    u.Username,
    u.Role,
    u.ClearanceLevel,
    u.StudentID,
    u.InstructorID,
    u.TAID
FROM dbo.Users AS u
WHERE u.ClearanceLevel <= 1                                   -- row classification  <= C
  AND dbo.fn_MLS_TableLevel(N'Users') <= 1;   -- table classification <= C
GO

PRINT 'Created: MLS_Users_ConfidentialView (for Confidential users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 3: SECRET VIEW (Clearance Level: S = 2)  -  Users
-- User sees only rows classified S or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Users_SecretView AS
SELECT
    u.UserID,
    u.Username,
    u.Role,
    u.ClearanceLevel,
    u.StudentID,
    u.InstructorID,
    u.TAID
FROM dbo.Users AS u
WHERE u.ClearanceLevel <= 2                                   -- row classification  <= S
  AND dbo.fn_MLS_TableLevel(N'Users') <= 2;   -- table classification <= S
GO

PRINT 'Created: MLS_Users_SecretView (for Secret users)';
GO

-- ----------------------------------------------------------------------------
-- VIEW 4: TOPSECRET VIEW (Clearance Level: TS = 3)  -  Users
-- User sees only rows classified TS or lower
-- ----------------------------------------------------------------------------

CREATE OR ALTER VIEW dbo.MLS_Users_TopSecretView AS
SELECT
    u.UserID,
    u.Username,
    u.Role,
    u.ClearanceLevel,
    u.StudentID,
    u.InstructorID,
    u.TAID
FROM dbo.Users AS u
WHERE u.ClearanceLevel <= 3                                   -- row classification  <= TS
  AND dbo.fn_MLS_TableLevel(N'Users') <= 3;   -- table classification <= TS
GO

PRINT 'Created: MLS_Users_TopSecretView (for Top Secret users)';
GO

PRINT '';
GO

PRINT '============================================================';
PRINT '28 classification views created (7 tables x 4 clearance levels).';
PRINT '============================================================';
GO

-- 
-- PART 9: DENY direct SELECT on the 28 views  (defence in depth)
--   02_rbac.sql already has DENY SELECT ON SCHEMA::dbo for the 5 roles. This repeats it on the views
--   themselves so that the views stay unreadable even if the schema-level DENY is ever REVOKEd.
--   Ownership chaining is not affected: the RBAC procedures (owner dbo) still read the views, because
--   permissions on objects reached through an unbroken ownership chain are not checked.
--   Only DENY on objects created by this file. Skipped (with a message) if 02_rbac.sql has not been run.
-- 
IF DATABASE_PRINCIPAL_ID(N'SRMS_Admin') IS NULL OR DATABASE_PRINCIPAL_ID(N'SRMS_Instructor') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'SRMS_TA') IS NULL OR DATABASE_PRINCIPAL_ID(N'SRMS_Student') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'SRMS_Guest') IS NULL
BEGIN
    PRINT 'SRMS_* roles not found (02_rbac.sql not run yet): DENY skipped. Run this file again after 02_rbac.sql.';
END
ELSE
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        (SELECT STRING_AGG(CAST(N'DENY SELECT ON dbo.' + QUOTENAME(v.name)
                + N' TO SRMS_Admin, SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;' AS NVARCHAR(MAX)), NCHAR(10))
         FROM sys.views AS v
         WHERE v.schema_id = SCHEMA_ID(N'dbo') AND v.name LIKE N'MLS[_]%View');
    IF @sql IS NOT NULL EXEC (@sql);
    PRINT 'DENY SELECT applied on the 28 MLS views for the 5 application roles.';
END
GO

PRINT 'Next: run 03b_mls_rbac_integration.sql';
GO
