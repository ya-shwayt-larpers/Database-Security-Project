USE SRMS_DB;
GO
/*==============================================================================
  03b_mls_rbac_integration.sql  -  plugs MLS into the existing RBAC procedures   Owner: Janna
  Run order: 01_schema -> 02_rbac -> 99_seed_data -> 03_mls -> 03a_mls_views -> 03b (this file)

  WHAT THIS FILE DOES
    Re-issues 8 of Alaa's procedures with CREATE OR ALTER. Each body is an EXACT copy
    of 02_rbac.sql; the ONLY differences are the lines marked  -- [MLS]  (they replace the
    "-- TODO MLS" placeholders and replace  dbo.<Table>  by the Section-8-style classification views
    dbo.MLS_<Table>_PublicView / _ConfidentialView / _SecretView / _TopSecretView; the view that matches
    the caller's clearance (@Clearance, returned by sp_Rbac_Check) is the one that returns rows).
    sp_Rbac_Check is NOT touched. No role, user, GRANT, DENY or REVOKE is created or changed;
    CREATE OR ALTER keeps the permissions that 02_rbac.sql already granted/denied.

  IF 02_rbac.sql IS RE-RUN it restores the original procedures: run this file again.
  TO UNDO: run 03r_rollback_to_original_rbac.sql (the same 8 procedures, unchanged, from 02_rbac.sql).
==============================================================================*/

-- Guard: stop (skip every later batch) if the prerequisites are missing.
IF OBJECT_ID(N'dbo.sp_Rbac_Check', N'P') IS NULL
   OR OBJECT_ID(N'dbo.sp_Users_Manage', N'P') IS NULL
   OR OBJECT_ID(N'dbo.sp_MLS_EnforceRead', N'P') IS NULL
   OR OBJECT_ID(N'dbo.MLS_Users_TopSecretView', N'V') IS NULL
BEGIN
    RAISERROR(N'Prerequisites missing: run 01_schema, 02_rbac, 03_mls and 03a_mls_views first. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_Course_PublicInfo
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Course_PublicInfo', @Role OUTPUT, @Clearance OUTPUT;
    -- [MLS] No Read Up (table level here, row level in the MLS_Courses_*View views)
    EXEC dbo.sp_MLS_EnforceReadTable @UserID, N'Courses';

    SELECT CourseID, CourseName, PublicInfo
    FROM (SELECT * FROM dbo.MLS_Courses_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Courses
          UNION ALL SELECT * FROM dbo.MLS_Courses_ConfidentialView WHERE @Clearance = 1
          UNION ALL SELECT * FROM dbo.MLS_Courses_SecretView WHERE @Clearance = 2
          UNION ALL SELECT * FROM dbo.MLS_Courses_TopSecretView WHERE @Clearance = 3) AS c;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Profile_View
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Profile_View', @Role OUTPUT, @Clearance OUTPUT;
    -- [MLS] No Read Up: the table holding this role's profile must not be above the user's clearance
    DECLARE @MlsTable NVARCHAR(50) = CASE @Role WHEN N'Student'    THEN N'Students'
                                                WHEN N'Instructor' THEN N'Instructors'
                                                WHEN N'TA'         THEN N'TAs'
                                                ELSE N'Users' END;
    EXEC dbo.sp_MLS_EnforceReadTable @UserID, @MlsTable;
    -- TODO Inference / Flow (other modules)

    DECLARE @StudentID INT, @InstructorID INT, @TAID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    IF @Role = N'Student'
        SELECT StudentID, FullName, Email, Phone, DOB, Department
        FROM (SELECT * FROM dbo.MLS_Students_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Students
              UNION ALL SELECT * FROM dbo.MLS_Students_ConfidentialView WHERE @Clearance = 1
              UNION ALL SELECT * FROM dbo.MLS_Students_SecretView WHERE @Clearance = 2
              UNION ALL SELECT * FROM dbo.MLS_Students_TopSecretView WHERE @Clearance = 3) AS s
        WHERE StudentID = @StudentID;
    ELSE IF @Role = N'Instructor'
        SELECT InstructorID, FullName, Email
        FROM (SELECT * FROM dbo.MLS_Instructors_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Instructors
              UNION ALL SELECT * FROM dbo.MLS_Instructors_ConfidentialView WHERE @Clearance = 1
              UNION ALL SELECT * FROM dbo.MLS_Instructors_SecretView WHERE @Clearance = 2
              UNION ALL SELECT * FROM dbo.MLS_Instructors_TopSecretView WHERE @Clearance = 3) AS i
        WHERE InstructorID = @InstructorID;
    ELSE IF @Role = N'TA'
        SELECT TAID, FullName, Email
        FROM (SELECT * FROM dbo.MLS_TAs_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.TAs
              UNION ALL SELECT * FROM dbo.MLS_TAs_ConfidentialView WHERE @Clearance = 1
              UNION ALL SELECT * FROM dbo.MLS_TAs_SecretView WHERE @Clearance = 2
              UNION ALL SELECT * FROM dbo.MLS_TAs_TopSecretView WHERE @Clearance = 3) AS t
        WHERE TAID = @TAID;
    ELSE   -- Admin ملوش جدول بروفايل، فبنعرض حسابه
        SELECT UserID, Username, Role, ClearanceLevel
        FROM (SELECT * FROM dbo.MLS_Users_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Users
              UNION ALL SELECT * FROM dbo.MLS_Users_ConfidentialView WHERE @Clearance = 1
              UNION ALL SELECT * FROM dbo.MLS_Users_SecretView WHERE @Clearance = 2
              UNION ALL SELECT * FROM dbo.MLS_Users_TopSecretView WHERE @Clearance = 3) AS u
        WHERE UserID = @UserID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Grades_View
    @UserID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Grades_View', @Role OUTPUT, @Clearance OUTPUT;
    -- [MLS] No Read Up (table level here, row level in the MLS_Grades_*View views)
    EXEC dbo.sp_MLS_EnforceReadTable @UserID, N'Grades';
    -- TODO Inference / Flow (other modules)

    DECLARE @StudentID INT, @InstructorID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID
    FROM dbo.Users
    WHERE UserID = @UserID;

    SELECT g.GradeID, g.StudentID, g.CourseID, g.GradeValue, g.DateEntered, g.Published
    FROM (SELECT * FROM dbo.MLS_Grades_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Grades
          UNION ALL SELECT * FROM dbo.MLS_Grades_ConfidentialView WHERE @Clearance = 1
          UNION ALL SELECT * FROM dbo.MLS_Grades_SecretView WHERE @Clearance = 2
          UNION ALL SELECT * FROM dbo.MLS_Grades_TopSecretView WHERE @Clearance = 3) AS g
    WHERE @Role = N'Admin'
       OR (@Role = N'Student'    AND g.StudentID = @StudentID AND g.Published = 1)
       OR (@Role = N'Instructor' AND g.CourseID IN
              (SELECT CourseID FROM dbo.Courses WHERE InstructorID = @InstructorID));
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Attendance_View
    @UserID   INT,
    @CourseID INT = NULL      -- اختياري: لو عايزة كورس واحد بس
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Attendance_View', @Role OUTPUT, @Clearance OUTPUT;
    -- [MLS] No Read Up (table level here, row level in the MLS_Attendance_*View views)
    EXEC dbo.sp_MLS_EnforceReadTable @UserID, N'Attendance';
    -- TODO Inference / Flow (other modules)

    DECLARE @StudentID INT, @InstructorID INT, @TAID INT;
    SELECT @StudentID = StudentID, @InstructorID = InstructorID, @TAID = TAID
    FROM dbo.Users
    WHERE UserID = @UserID;

    SELECT a.AttendanceID, a.StudentID, a.CourseID, a.Status, a.DateRecorded
    FROM (SELECT * FROM dbo.MLS_Attendance_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Attendance
          UNION ALL SELECT * FROM dbo.MLS_Attendance_ConfidentialView WHERE @Clearance = 1
          UNION ALL SELECT * FROM dbo.MLS_Attendance_SecretView WHERE @Clearance = 2
          UNION ALL SELECT * FROM dbo.MLS_Attendance_TopSecretView WHERE @Clearance = 3) AS a
    WHERE (@CourseID IS NULL OR a.CourseID = @CourseID)
      AND (   @Role = N'Admin'
           OR (@Role = N'Student'    AND a.StudentID = @StudentID)
           OR (@Role = N'Instructor' AND a.CourseID IN
                  (SELECT CourseID FROM dbo.Courses WHERE InstructorID = @InstructorID))
           OR (@Role = N'TA'         AND a.CourseID IN
                  (SELECT CourseID FROM dbo.TA_Courses WHERE TAID = @TAID)) );
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Profile_Edit
    @UserID   INT,
    @FullName NVARCHAR(100),
    @Email    NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20), @Clearance INT;
    EXEC dbo.sp_Rbac_Check @UserID, N'Profile_Edit', @Role OUTPUT, @Clearance OUTPUT;
    -- [MLS] No Write Down: target = the table this role's profile is stored in
    DECLARE @MlsTable NVARCHAR(50) = CASE @Role WHEN N'Instructor' THEN N'Instructors'
                                                WHEN N'TA'         THEN N'TAs' END;
    IF @MlsTable IS NOT NULL
        EXEC dbo.sp_MLS_EnforceWriteTable @UserID, @MlsTable;
    -- TODO Flow (other modules)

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
    -- [MLS] No Write Down: target = the existing grade row, or the Grades table level for a new row
    DECLARE @MlsLvl INT = ISNULL((SELECT ClearanceLevel FROM dbo.Grades
                                  WHERE StudentID = @StudentID AND CourseID = @CourseID),
                                 dbo.fn_MLS_TableLevel(N'Grades'));
    EXEC dbo.sp_MLS_EnforceWrite @UserID, N'Grades', @MlsLvl;
    -- TODO Flow (other modules)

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
    -- [MLS] No Write Down: target = the existing attendance row, or the Attendance table level for a new row
    DECLARE @MlsLvl INT = ISNULL((SELECT ClearanceLevel FROM dbo.Attendance
                                  WHERE AttendanceID = @AttendanceID),
                                 dbo.fn_MLS_TableLevel(N'Attendance'));
    EXEC dbo.sp_MLS_EnforceWrite @UserID, N'Attendance', @MlsLvl;
    -- TODO Flow (other modules)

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

    -- [MLS] Users is Top Secret: List = No Read Up, every other action = No Write Down
    IF @Action = N'List'
    BEGIN
        EXEC dbo.sp_MLS_EnforceReadTable @UserID, N'Users';
    END
    ELSE IF @Action IN (N'Add', N'SetRole', N'SetClearance', N'Delete')
    BEGIN
        EXEC dbo.sp_MLS_EnforceWriteTable @UserID, N'Users';
    END

    ---------------<< List >>----------------
    IF @Action = N'List'
    BEGIN
        SELECT UserID, Username, Role, ClearanceLevel, StudentID, InstructorID, TAID
        FROM (SELECT * FROM dbo.MLS_Users_PublicView WHERE @Clearance = 0   -- [MLS] was: dbo.Users
              UNION ALL SELECT * FROM dbo.MLS_Users_ConfidentialView WHERE @Clearance = 1
              UNION ALL SELECT * FROM dbo.MLS_Users_SecretView WHERE @Clearance = 2
              UNION ALL SELECT * FROM dbo.MLS_Users_TopSecretView WHERE @Clearance = 3) AS u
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

SET NOEXEC OFF;
GO
PRINT '03b_mls_rbac_integration.sql finished: MLS is now enforced inside the RBAC procedures.';
GO
