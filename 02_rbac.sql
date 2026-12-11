USE SRMS_DB;
GO
/*==============================================================================
  02_rbac.sql  -  Access Control (RBAC)                          Owner: Alaa
  Run order: 01_schema -> 02_rbac -> 03 ... -> 99_seed_data
  Safe to run more than once.

  Contents:
    1. Logins, Roles, Users
    2. Permissions table (security matrix)
    3. Central check            sp_Rbac_Check
    4. View procedures          Course, Profile, Grades, Attendance
    5. Edit procedures          Profile, Grades, Attendance
    6. User management          sp_Users_Manage (Admin only)
    7. Role requests (Part B)   Submit, MyRequests, ListPending, Review
    8. GRANT / DENY / REVOKE    (must stay LAST: the procedures must exist first)

  Tests are in sql/tests/02_rbac_tests.sql
==============================================================================*/


--------------------------------------------------------------------------------
-- 1. LOGINS, ROLES, USERS
--------------------------------------------------------------------------------

---------------<< 1.1 logins (server level, SQL authentication) >>----------------
USE master;
GO
IF SUSER_ID(N'srms_admin')      IS NULL CREATE LOGIN srms_admin      WITH PASSWORD = N'Admin@1234',      CHECK_POLICY = OFF;
IF SUSER_ID(N'srms_instructor') IS NULL CREATE LOGIN srms_instructor WITH PASSWORD = N'Instructor@1234', CHECK_POLICY = OFF;
IF SUSER_ID(N'srms_ta')         IS NULL CREATE LOGIN srms_ta         WITH PASSWORD = N'Ta@1234',         CHECK_POLICY = OFF;
IF SUSER_ID(N'srms_student')    IS NULL CREATE LOGIN srms_student    WITH PASSWORD = N'Student@1234',    CHECK_POLICY = OFF;
IF SUSER_ID(N'srms_guest')      IS NULL CREATE LOGIN srms_guest      WITH PASSWORD = N'Guest@1234',      CHECK_POLICY = OFF;
GO

USE SRMS_DB;
GO

---------------<< 1.2 roles (database level) >>----------------
IF DATABASE_PRINCIPAL_ID(N'SRMS_Admin')      IS NULL CREATE ROLE SRMS_Admin;
IF DATABASE_PRINCIPAL_ID(N'SRMS_Instructor') IS NULL CREATE ROLE SRMS_Instructor;
IF DATABASE_PRINCIPAL_ID(N'SRMS_TA')         IS NULL CREATE ROLE SRMS_TA;
IF DATABASE_PRINCIPAL_ID(N'SRMS_Student')    IS NULL CREATE ROLE SRMS_Student;
IF DATABASE_PRINCIPAL_ID(N'SRMS_Guest')      IS NULL CREATE ROLE SRMS_Guest;
GO

---------------<< 1.3 users (database level, one per login) >>----------------
DROP USER IF EXISTS u_SRMS_Admin;
DROP USER IF EXISTS u_SRMS_Instructor;
DROP USER IF EXISTS u_SRMS_TA;
DROP USER IF EXISTS u_SRMS_Student;
DROP USER IF EXISTS u_SRMS_Guest;

CREATE USER u_SRMS_Admin      FOR LOGIN srms_admin;
CREATE USER u_SRMS_Instructor FOR LOGIN srms_instructor;
CREATE USER u_SRMS_TA         FOR LOGIN srms_ta;
CREATE USER u_SRMS_Student    FOR LOGIN srms_student;
CREATE USER u_SRMS_Guest      FOR LOGIN srms_guest;
GO

---------------<< 1.4 role membership >>----------------
ALTER ROLE SRMS_Admin      ADD MEMBER u_SRMS_Admin;
ALTER ROLE SRMS_Instructor ADD MEMBER u_SRMS_Instructor;
ALTER ROLE SRMS_TA         ADD MEMBER u_SRMS_TA;
ALTER ROLE SRMS_Student    ADD MEMBER u_SRMS_Student;
ALTER ROLE SRMS_Guest      ADD MEMBER u_SRMS_Guest;
GO


--------------------------------------------------------------------------------
-- 2. PERMISSIONS TABLE (security matrix)
--------------------------------------------------------------------------------
DROP TABLE IF EXISTS dbo.Permissions;
GO

CREATE TABLE dbo.Permissions (
    Role       NVARCHAR(20) NOT NULL,
    Permission NVARCHAR(50) NOT NULL,
    PRIMARY KEY (Role, Permission)
);
GO

INSERT INTO dbo.Permissions (Role, Permission) VALUES
-- Admin
(N'Admin', N'Profile_View'),
(N'Admin', N'Profile_Edit'),
(N'Admin', N'Grades_View'),
(N'Admin', N'Grades_Edit'),
(N'Admin', N'Attendance_View'),
(N'Admin', N'Attendance_Edit'),
(N'Admin', N'Users_Manage'),
(N'Admin', N'Course_PublicInfo'),
(N'Admin', N'Students_View'),
-- Instructor
(N'Instructor', N'Profile_View'),
(N'Instructor', N'Profile_Edit'),
(N'Instructor', N'Grades_View'),
(N'Instructor', N'Grades_Edit'),
(N'Instructor', N'Attendance_View'),
(N'Instructor', N'Attendance_Edit'),
(N'Instructor', N'Course_PublicInfo'),
(N'Instructor', N'Students_View'),
-- TA
(N'TA', N'Profile_View'),
(N'TA', N'Profile_Edit'),
(N'TA', N'Attendance_View'),
(N'TA', N'Attendance_Edit'),
(N'TA', N'Course_PublicInfo'),
(N'TA', N'Students_View'),
(N'TA', N'RoleRequest_Submit'),
-- Student
(N'Student', N'Profile_View'),
(N'Student', N'Grades_View'),
(N'Student', N'Attendance_View'),
(N'Student', N'Course_PublicInfo'),
(N'Student', N'RoleRequest_Submit'),
-- Guest
(N'Guest', N'Course_PublicInfo');
GO


--------------------------------------------------------------------------------
-- 3. CENTRAL RBAC CHECK  (every procedure calls this first)
--------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_Rbac_Check
    @UserID     INT,
    @Permission NVARCHAR(50),
    @Role       NVARCHAR(20) OUTPUT,
    @Clearance  INT          OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    -- 1) هات الـ Role والـ Clearance من جدول Users
    SELECT @Role = Role, @Clearance = ClearanceLevel
    FROM dbo.Users
    WHERE UserID = @UserID;

    -- 2) لو المستخدم مش موجود
    IF @Role IS NULL
        THROW 50001, N'Access denied (RBAC): unknown user.', 1;

    -- 3) لو الاتصال بـ login مش بتاع نفس الـ Role (مثلا Student بيبعت UserID بتاع Admin)
    --    الـ sa والـ db_owner مش بيتأثروا بالشرط ده (للتطوير)
    IF IS_MEMBER(N'db_owner') = 0
       AND ISNULL(IS_MEMBER(N'SRMS_' + @Role), 0) = 0
        THROW 50001, N'Access denied (RBAC): connection role does not match the user role.', 1;

    -- 4) هل الـ Role عنده الصلاحية دي؟
    IF NOT EXISTS (SELECT 1 FROM dbo.Permissions
                   WHERE Role = @Role AND Permission = @Permission)
        THROW 50001, N'Access denied (RBAC): your role is not allowed to perform this operation.', 1;
END;
GO


--------------------------------------------------------------------------------
-- 4. VIEW PROCEDURES
--------------------------------------------------------------------------------

---------------<< 4.1 public course info (all roles) >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Course_PublicInfo
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Course_PublicInfo', @Role OUTPUT, @Clearance OUTPUT;

    SELECT CourseID, CourseName, PublicInfo
    FROM dbo.Courses;
END;
GO

---------------<< 4.2 view own profile >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Profile_View
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Profile_View', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS / Flow

    DECLARE @StudentID INT, @InstructorID INT, @TAID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    IF @Role = N'Student'
        SELECT StudentID, FullName, Email, Phone, DOB, Department
        FROM dbo.Students
        WHERE StudentID = @StudentID;
    ELSE IF @Role = N'Instructor'
        SELECT InstructorID, FullName, Email
        FROM dbo.Instructors
        WHERE InstructorID = @InstructorID;
    ELSE IF @Role = N'TA'
        SELECT TAID, FullName, Email
        FROM dbo.TAs
        WHERE TAID = @TAID;
    ELSE   -- Admin ملوش جدول بروفايل، فبنعرض حسابه
        SELECT UserID, Username, Role, ClearanceLevel
        FROM dbo.Users
        WHERE UserID = @UserID;
END;
GO

---------------<< 4.3 view grades >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Grades_View
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Grades_View', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Read Up) / Inference / Flow

    DECLARE @StudentID INT, @InstructorID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID
    FROM dbo.Users
    WHERE UserID = @UserID;

    SELECT g.GradeID, g.StudentID, g.CourseID, g.GradeValue, g.DateEntered, g.Published
    FROM dbo.Grades g
    WHERE @Role = N'Admin'
       OR (@Role = N'Student'    AND g.StudentID = @StudentID AND g.Published = 1)
       OR (@Role = N'Instructor' AND g.CourseID IN
              (SELECT CourseID FROM dbo.Courses WHERE InstructorID = @InstructorID));
END;
GO

---------------<< 4.4 view attendance >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Attendance_View
    @UserID   INT,
    @CourseID INT = NULL      -- اختياري: لو عايزة كورس واحد بس
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Attendance_View', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Read Up) / Inference / Flow

    DECLARE @StudentID INT, @InstructorID INT, @TAID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    SELECT a.AttendanceID, a.StudentID, a.CourseID, a.Status, a.DateRecorded
    FROM dbo.Attendance a
    WHERE (@CourseID IS NULL OR a.CourseID = @CourseID)
      AND (   @Role = N'Admin'
           OR (@Role = N'Student'    AND a.StudentID = @StudentID)
           OR (@Role = N'Instructor' AND a.CourseID IN
                  (SELECT CourseID FROM dbo.Courses WHERE InstructorID = @InstructorID))
           OR (@Role = N'TA'         AND a.CourseID IN
                  (SELECT CourseID FROM dbo.TA_Courses WHERE TAID = @TAID)) );
END;
GO


---------------<< 4.5 view students (by role scope) >>----------------
-- Admin: all students.  Instructor: students enrolled in own courses.
-- TA: students enrolled in the courses assigned to the TA.
CREATE OR ALTER PROCEDURE dbo.sp_Students_View
    @UserID   INT,
    @CourseID INT = NULL      -- اختياري: كورس واحد بس
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Students_View', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Read Up) / Inference / Flow

    DECLARE @InstructorID INT, @TAID INT;
    SELECT @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    SELECT s.StudentID, s.FullName, s.Email, s.Department, e.CourseID
    FROM dbo.Students s
    JOIN dbo.Enrollments e ON e.StudentID = s.StudentID
    WHERE (@CourseID IS NULL OR e.CourseID = @CourseID)
      AND (   @Role = N'Admin'
           OR (@Role = N'Instructor' AND e.CourseID IN
                  (SELECT CourseID FROM dbo.Courses WHERE InstructorID = @InstructorID))
           OR (@Role = N'TA'         AND e.CourseID IN
                  (SELECT CourseID FROM dbo.TA_Courses WHERE TAID = @TAID)) )
    ORDER BY e.CourseID, s.StudentID;
END;
GO


--------------------------------------------------------------------------------
-- 5. EDIT PROCEDURES
--------------------------------------------------------------------------------

---------------<< 5.1 edit own profile >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Profile_Edit
    @UserID   INT,
    @FullName NVARCHAR(100),
    @Email    NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Profile_Edit', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Write Down) / Flow

    DECLARE @InstructorID INT, @TAID INT;
    SELECT @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    IF @Role = N'Instructor'
        UPDATE dbo.Instructors
        SET FullName = @FullName, Email = @Email
        WHERE InstructorID = @InstructorID;
    ELSE IF @Role = N'TA'
        UPDATE dbo.TAs
        SET FullName = @FullName, Email = @Email
        WHERE TAID = @TAID;
END;
GO

---------------<< 5.2 enter / edit a grade >>----------------
CREATE OR ALTER PROCEDURE dbo.sp_Grades_Edit
    @UserID     INT,
    @StudentID  INT,
    @CourseID   INT,
    @GradeValue DECIMAL(5,2),
    @Published  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Grades_Edit', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Write Down) / Flow

    DECLARE @InstructorID INT;
    SELECT @InstructorID = InstructorID FROM dbo.Users WHERE UserID = @UserID;

    -- الـ Instructor يعدل في كورساته بس (الـ Admin مفتوح له كل حاجة)
    IF @Role = N'Instructor'
       AND NOT EXISTS (SELECT 1 FROM dbo.Courses
                       WHERE CourseID = @CourseID AND InstructorID = @InstructorID)
        THROW 50001, N'Access denied (RBAC): this course is not yours.', 1;

    -- الطالب لازم يكون مسجل في الكورس
    IF NOT EXISTS (SELECT 1 FROM dbo.Enrollments
                   WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 51002, N'The student is not enrolled in this course.', 1;

    -- لو الدرجة موجودة نعدلها، لو لأ نضيف صف جديد
    IF EXISTS (SELECT 1 FROM dbo.Grades WHERE StudentID = @StudentID AND CourseID = @CourseID)
        UPDATE dbo.Grades
        SET GradeValue = @GradeValue, Published = @Published, DateEntered = GETDATE()
        WHERE StudentID = @StudentID AND CourseID = @CourseID;
    ELSE
        INSERT INTO dbo.Grades (StudentID, CourseID, GradeValue, DateEntered, Published, ClearanceLevel)
        VALUES (@StudentID, @CourseID, @GradeValue, GETDATE(), @Published, 2);
END;
GO

---------------<< 5.3 record / edit attendance >>----------------
-- @AttendanceID فاضي: سجل جديد.   @AttendanceID موجود: نعدل الحالة بس.
CREATE OR ALTER PROCEDURE dbo.sp_Attendance_Edit
    @UserID       INT,
    @StudentID    INT,
    @CourseID     INT,
    @Status       BIT,                 -- 1 حاضر، 0 غايب
    @AttendanceID INT      = NULL,
    @DateRecorded DATETIME = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Attendance_Edit', @Role OUTPUT, @Clearance OUTPUT;
    -- TODO MLS (No Write Down) / Flow

    DECLARE @InstructorID INT, @TAID INT;
    SELECT @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    IF @Role = N'Instructor'
       AND NOT EXISTS (SELECT 1 FROM dbo.Courses
                       WHERE CourseID = @CourseID AND InstructorID = @InstructorID)
        THROW 50001, N'Access denied (RBAC): this course is not yours.', 1;

    IF @Role = N'TA'
       AND NOT EXISTS (SELECT 1 FROM dbo.TA_Courses
                       WHERE CourseID = @CourseID AND TAID = @TAID)
        THROW 50001, N'Access denied (RBAC): this course is not assigned to you.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Enrollments
                   WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 51002, N'The student is not enrolled in this course.', 1;

    IF @AttendanceID IS NULL
        INSERT INTO dbo.Attendance (StudentID, CourseID, Status, DateRecorded, ClearanceLevel)
        VALUES (@StudentID, @CourseID, @Status, ISNULL(@DateRecorded, GETDATE()), 2);
    ELSE
    BEGIN
        UPDATE dbo.Attendance
        SET Status = @Status
        WHERE AttendanceID = @AttendanceID AND StudentID = @StudentID AND CourseID = @CourseID;

        IF @@ROWCOUNT = 0
            THROW 51004, N'Attendance record not found for this student and course.', 1;
    END
END;
GO


--------------------------------------------------------------------------------
-- 6. USER MANAGEMENT (Admin only)
--------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_Users_Manage
    @UserID        INT,
    @Action        NVARCHAR(20),         -- List / Add / SetRole / SetClearance / Delete
    @TargetUserID  INT           = NULL,
    @Username      NVARCHAR(50)  = NULL,
    @Password      NVARCHAR(100) = NULL,
    @NewRole       NVARCHAR(20)  = NULL,
    @NewClearance  INT           = NULL,
    @StudentID     INT           = NULL,
    @InstructorID  INT           = NULL,
    @TAID          INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @CallerRole NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Users_Manage', @CallerRole OUTPUT, @Clearance OUTPUT;

    ---------------<< List >>----------------
    IF @Action = N'List'
    BEGIN
        SELECT UserID, Username, Role, ClearanceLevel, StudentID, InstructorID, TAID
        FROM dbo.Users
        ORDER BY UserID;
    END

    ---------------<< Add >>----------------
    ELSE IF @Action = N'Add'
    BEGIN
        IF @Username IS NULL OR @Password IS NULL OR @NewRole IS NULL
            THROW 51005, N'Username, password and role are required.', 1;
        IF @NewRole NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
            THROW 51006, N'Invalid role.', 1;
        IF EXISTS (SELECT 1 FROM dbo.Users WHERE Username = @Username)
            THROW 51007, N'Username already exists.', 1;

        INSERT INTO dbo.Users (Username, PasswordHash, Role, ClearanceLevel, StudentID, InstructorID, TAID)
        VALUES (@Username,
                HASHBYTES('SHA2_256', @Password),
                @NewRole,
                ISNULL(@NewClearance, CASE @NewRole WHEN N'Admin' THEN 3 WHEN N'Guest' THEN 0 ELSE 2 END),
                @StudentID, @InstructorID, @TAID);

        SELECT SCOPE_IDENTITY() AS NewUserID;
    END

    ---------------<< SetRole >>----------------
    ELSE IF @Action = N'SetRole'
    BEGIN
        IF @NewRole NOT IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')
            THROW 51006, N'Invalid role.', 1;

        UPDATE dbo.Users SET Role = @NewRole WHERE UserID = @TargetUserID;
        IF @@ROWCOUNT = 0
            THROW 51008, N'Target user not found.', 1;
    END

    ---------------<< SetClearance >>----------------
    ELSE IF @Action = N'SetClearance'
    BEGIN
        IF @NewClearance IS NULL OR @NewClearance NOT BETWEEN 0 AND 3
            THROW 51009, N'Clearance must be between 0 and 3.', 1;

        UPDATE dbo.Users SET ClearanceLevel = @NewClearance WHERE UserID = @TargetUserID;
        IF @@ROWCOUNT = 0
            THROW 51008, N'Target user not found.', 1;
    END

    ---------------<< Delete >>----------------
    ELSE IF @Action = N'Delete'
    BEGIN
        IF @TargetUserID = @UserID
            THROW 51010, N'You cannot delete your own account.', 1;

        DELETE FROM dbo.Users WHERE UserID = @TargetUserID;
        IF @@ROWCOUNT = 0
            THROW 51008, N'Target user not found.', 1;
    END

    ELSE
        THROW 51011, N'Unknown action.', 1;
END;
GO


--------------------------------------------------------------------------------
-- 7. ROLE REQUESTS (Part B)
--    Student -> TA and TA -> Instructor. The role changes only when the Admin approves.
--    DROP + CREATE (not CREATE OR ALTER) because this was the form that worked in DataGrip.
--------------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS dbo.sp_RoleRequest_Submit;
DROP PROCEDURE IF EXISTS dbo.sp_RoleRequest_MyRequests;
DROP PROCEDURE IF EXISTS dbo.sp_RoleRequest_ListPending;
DROP PROCEDURE IF EXISTS dbo.sp_RoleRequest_Review;
GO

---------------<< 7.1 submit a request (Student / TA) >>----------------
CREATE PROCEDURE dbo.sp_RoleRequest_Submit
    @UserID        INT,
    @RequestedRole NVARCHAR(20),
    @Reason        NVARCHAR(500),
    @Comments      NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'RoleRequest_Submit', @Role OUTPUT, @Clearance OUTPUT;

    -- الترقيات المسموحة بس
    IF NOT (   (@Role = N'Student' AND @RequestedRole = N'TA')
            OR (@Role = N'TA'      AND @RequestedRole = N'Instructor'))
        THROW 51012, N'This role upgrade is not allowed.', 1;

    IF LEN(LTRIM(RTRIM(ISNULL(@Reason, N'')))) = 0
        THROW 51013, N'A reason is required.', 1;

    -- مينفعش أكتر من طلب معلّق
    IF EXISTS (SELECT 1 FROM dbo.RoleRequests WHERE UserID = @UserID AND Status = N'Pending')
        THROW 51014, N'You already have a pending request.', 1;

    -- بنسجل الطلب بس. الـ Role في Users ما بيتغيرش هنا.
    INSERT INTO dbo.RoleRequests (UserID, CurrentRole, RequestedRole, Reason, Comments, Status, RequestDate)
    VALUES (@UserID, @Role, @RequestedRole, @Reason, @Comments, N'Pending', GETDATE());
END;
GO

---------------<< 7.2 my requests (the requester sees the status) >>----------------
CREATE PROCEDURE dbo.sp_RoleRequest_MyRequests
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'RoleRequest_Submit', @Role OUTPUT, @Clearance OUTPUT;

    SELECT RequestID, CurrentRole, RequestedRole, Reason, Comments, Status, RequestDate, ReviewDate
    FROM dbo.RoleRequests
    WHERE UserID = @UserID
    ORDER BY RequestDate DESC;
END;
GO

---------------<< 7.3 pending requests (Admin) >>----------------
CREATE PROCEDURE dbo.sp_RoleRequest_ListPending
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Users_Manage', @Role OUTPUT, @Clearance OUTPUT;

    SELECT rr.RequestID, u.Username, rr.CurrentRole, rr.RequestedRole,
           rr.Reason, rr.RequestDate, rr.Status
    FROM dbo.RoleRequests rr
    JOIN dbo.Users u ON u.UserID = rr.UserID
    WHERE rr.Status = N'Pending'
    ORDER BY rr.RequestDate;
END;
GO

---------------<< 7.4 approve / deny (Admin only) >>----------------
CREATE PROCEDURE dbo.sp_RoleRequest_Review
    @UserID    INT,                  -- الأدمن
    @RequestID INT,
    @Decision  NVARCHAR(10)          -- 'Approved' أو 'Denied'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Users_Manage', @Role OUTPUT, @Clearance OUTPUT;

    IF @Decision NOT IN (N'Approved', N'Denied')
        THROW 51015, N'Decision must be Approved or Denied.', 1;

    -- التحقق قبل ما نفتح transaction
    DECLARE @TargetUser INT, @NewRole NVARCHAR(20);
    SELECT @TargetUser = UserID, @NewRole = RequestedRole
    FROM dbo.RoleRequests
    WHERE RequestID = @RequestID AND Status = N'Pending';

    IF @TargetUser IS NULL
        THROW 51016, N'Request not found or already reviewed.', 1;

    BEGIN TRY
        BEGIN TRAN;

            -- لو موافقة: نغيّر الـ Role. لو رفض: الـ Role زي ما هو.
            IF @Decision = N'Approved'
                UPDATE dbo.Users SET Role = @NewRole WHERE UserID = @TargetUser;

            UPDATE dbo.RoleRequests
            SET Status = @Decision, ReviewedBy = @UserID, ReviewDate = GETDATE()
            WHERE RequestID = @RequestID;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH
END;
GO


--------------------------------------------------------------------------------
-- 8. GRANT / DENY / REVOKE   (keep this section LAST)
--------------------------------------------------------------------------------

---------------<< 8.0 cleanup of the earlier practice exercise (safe if nothing to remove) >>----------------
REVOKE SELECT ON dbo.Courses FROM SRMS_Student;
GO

---------------<< 8.1 DENY: no direct access to the tables >>----------------
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo
    TO SRMS_Admin, SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;
GO

---------------<< 8.2 GRANT EXECUTE: each role gets its own procedures >>----------------
-- معلومات الكورسات العامة: الكل
GRANT EXECUTE ON dbo.sp_Course_PublicInfo TO SRMS_Admin, SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;

-- البروفايل
GRANT EXECUTE ON dbo.sp_Profile_View TO SRMS_Admin, SRMS_Instructor, SRMS_TA, SRMS_Student;
GRANT EXECUTE ON dbo.sp_Profile_Edit TO SRMS_Admin, SRMS_Instructor, SRMS_TA;

-- الدرجات (الـ Student يشوف درجاته المنشورة بس، والتقييد جوه الـ Procedure)
GRANT EXECUTE ON dbo.sp_Grades_View TO SRMS_Admin, SRMS_Instructor, SRMS_Student;
GRANT EXECUTE ON dbo.sp_Grades_Edit TO SRMS_Admin, SRMS_Instructor;

-- الطلاب (التقييد جوه الـ Procedure)
GRANT EXECUTE ON dbo.sp_Students_View TO SRMS_Admin, SRMS_Instructor, SRMS_TA;

-- الحضور
GRANT EXECUTE ON dbo.sp_Attendance_View TO SRMS_Admin, SRMS_Instructor, SRMS_TA, SRMS_Student;
GRANT EXECUTE ON dbo.sp_Attendance_Edit TO SRMS_Admin, SRMS_Instructor, SRMS_TA;

-- إدارة المستخدمين: Admin بس
GRANT EXECUTE ON dbo.sp_Users_Manage TO SRMS_Admin;
GO

-- طلبات الترقية (Part B)
GRANT EXECUTE ON dbo.sp_RoleRequest_Submit      TO SRMS_Student, SRMS_TA;
GRANT EXECUTE ON dbo.sp_RoleRequest_MyRequests  TO SRMS_Student, SRMS_TA;
GRANT EXECUTE ON dbo.sp_RoleRequest_ListPending TO SRMS_Admin;
GRANT EXECUTE ON dbo.sp_RoleRequest_Review      TO SRMS_Admin;
GO

---------------<< 8.3 explicit DENY EXECUTE on sensitive procedures >>----------------
DENY EXECUTE ON dbo.sp_Profile_View TO SRMS_Guest;
DENY EXECUTE ON dbo.sp_Profile_Edit TO SRMS_Student, SRMS_Guest;

DENY EXECUTE ON dbo.sp_Grades_View  TO SRMS_TA, SRMS_Guest;
DENY EXECUTE ON dbo.sp_Grades_Edit  TO SRMS_TA, SRMS_Student, SRMS_Guest;

DENY EXECUTE ON dbo.sp_Students_View TO SRMS_Student, SRMS_Guest;

DENY EXECUTE ON dbo.sp_Attendance_View TO SRMS_Guest;
DENY EXECUTE ON dbo.sp_Attendance_Edit TO SRMS_Student, SRMS_Guest;

DENY EXECUTE ON dbo.sp_Users_Manage TO SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;
DENY EXECUTE ON dbo.sp_RoleRequest_Submit      TO SRMS_Admin, SRMS_Instructor, SRMS_Guest;
DENY EXECUTE ON dbo.sp_RoleRequest_MyRequests  TO SRMS_Admin, SRMS_Instructor, SRMS_Guest;
DENY EXECUTE ON dbo.sp_RoleRequest_ListPending TO SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;
DENY EXECUTE ON dbo.sp_RoleRequest_Review      TO SRMS_Instructor, SRMS_TA, SRMS_Student, SRMS_Guest;
GO

---------------<< 8.4 REVOKE example >>----------------
-- REVOKE بيشيل الـ DENY (الوضع يرجع "مفيش حاجة") وبعدين نرجّع الـ DENY
REVOKE EXECUTE ON dbo.sp_Users_Manage FROM SRMS_Guest;
GO
DENY EXECUTE ON dbo.sp_Users_Manage TO SRMS_Guest;
GO
