-----------------<<< sql authentication "master" >>>----------------
USE SRMS_DB;
---------------<< login creation server level >>----------------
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
DROP USER IF EXISTS u_SRMS_Admin;
DROP USER IF EXISTS u_SRMS_Instructor;
DROP USER IF EXISTS u_SRMS_TA;
DROP USER IF EXISTS u_SRMS_Student;
DROP USER IF EXISTS u_SRMS_Guest;
---------------<< role creation database level >>----------------
 CREATE ROLE SRMS_Admin;
 CREATE ROLE SRMS_Instructor;
 CREATE ROLE SRMS_TA;
 CREATE ROLE SRMS_Student;
 CREATE ROLE SRMS_Guest;

---------------<< user creation database level >>----------------

CREATE USER u_SRMS_Admin      FOR LOGIN srms_admin;
CREATE USER u_SRMS_Instructor FOR LOGIN srms_instructor;
CREATE USER u_SRMS_TA         FOR LOGIN srms_ta;
CREATE USER u_SRMS_Student    FOR LOGIN srms_student;
CREATE USER u_SRMS_Guest      FOR LOGIN srms_guest;
GO

---------------<< role membership database level >>----------------
ALTER ROLE SRMS_Admin      ADD MEMBER u_SRMS_Admin;
ALTER ROLE SRMS_Instructor ADD MEMBER u_SRMS_Instructor;
ALTER ROLE SRMS_TA         ADD MEMBER u_SRMS_TA;
ALTER ROLE SRMS_Student    ADD MEMBER u_SRMS_Student;
ALTER ROLE SRMS_Guest      ADD MEMBER u_SRMS_Guest;
GO

-------------<<granting / revoking/ denying permissions to roles>>----------------

EXECUTE AS USER = N'u_SRMS_Student';
SELECT * FROM dbo.Courses;      -- المتوقع: خطأ permission denied
REVERT;
GO

-- 2) GRANT: نديله صلاحية القراءة
GRANT SELECT ON dbo.Courses TO SRMS_Student;
GO
EXECUTE AS USER = N'u_SRMS_Student';
SELECT * FROM dbo.Courses;      -- المتوقع: 3 كورسات
REVERT;
GO

-- 3) DENY: نمنعه صراحة (بيغلب الـ GRANT)
DENY SELECT ON dbo.Courses TO SRMS_Student;
GO
EXECUTE AS USER = N'u_SRMS_Student';
SELECT * FROM dbo.Courses;      -- المتوقع: خطأ رغم إن الـ GRANT لسه موجود
REVERT;
GO

-- 4) REVOKE: بيشيل الـ DENY (والـ GRANT) ويرجع الوضع "مفيش حاجة"
REVOKE SELECT ON dbo.Courses FROM SRMS_Student;
GO
EXECUTE AS USER = N'u_SRMS_Student';
SELECT * FROM dbo.Courses;      -- المتوقع: خطأ تاني (مفيش GRANT)
REVERT;
GO
---------------<< permissions table >>----------------

CREATE TABLE dbo.Permissions (
    Role       NVARCHAR(20) NOT NULL,
    Permission NVARCHAR(50) NOT NULL,
    PRIMARY KEY (Role, Permission)
);
GO

---------------<< matrix rows >>----------------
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
-- Instructor
(N'Instructor', N'Profile_View'),
(N'Instructor', N'Profile_Edit'),
(N'Instructor', N'Grades_View'),
(N'Instructor', N'Grades_Edit'),
(N'Instructor', N'Attendance_View'),
(N'Instructor', N'Attendance_Edit'),
(N'Instructor', N'Course_PublicInfo'),
-- TA
(N'TA', N'Profile_View'),
(N'TA', N'Profile_Edit'),
(N'TA', N'Attendance_View'),
(N'TA', N'Attendance_Edit'),
(N'TA', N'Course_PublicInfo'),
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


---------------<< central rbac check >>----------------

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

USE SRMS_DB;
GO

---------------<< 1) public course info (all roles) >>----------------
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

---------------<< 2) view own profile >>----------------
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

---------------<< 3) view grades >>----------------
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

---------------<< 4) view attendance >>----------------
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

DECLARE @s1    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'student1');
DECLARE @inst  INT = (SELECT UserID FROM dbo.Users WHERE Username = N'instructor1');
DECLARE @ta    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'ta1');
DECLARE @admin INT = (SELECT UserID FROM dbo.Users WHERE Username = N'admin1');
DECLARE @g     INT = (SELECT UserID FROM dbo.Users WHERE Username = N'guest1');
EXEC dbo.sp_Attendance_View @g;