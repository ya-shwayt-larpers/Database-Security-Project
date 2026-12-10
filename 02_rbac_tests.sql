USE SRMS_DB;
GO
-- 02_rbac_tests.sql : RBAC tests (12), owner Alaa. Put it in sql/tests/ (not part of the build order).
-- Run after 01_schema, 02_rbac, 99_seed_data. Select all (Ctrl+A) then execute.
-- Error 229 = SQL Server refused (DENY). Error 50001 = the procedure refused (RBAC check).
REVERT;
GO

DECLARE @admin INT = (SELECT UserID FROM dbo.Users WHERE Username = N'admin1');
DECLARE @inst  INT = (SELECT UserID FROM dbo.Users WHERE Username = N'instructor1');
DECLARE @ta    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'ta1');
DECLARE @s1    INT = (SELECT UserID FROM dbo.Users WHERE Username = N'student1');
DECLARE @guest INT = (SELECT UserID FROM dbo.Users WHERE Username = N'guest1');

-- T1: Student -> sp_Grades_Edit            expected: Error 229
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY EXEC dbo.sp_Grades_Edit @s1, 1001, 101, 95; PRINT 'T1 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T1 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T2: TA -> sp_Grades_View                 expected: Error 229
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY EXEC dbo.sp_Grades_View @UserID = @ta; PRINT 'T2 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T2 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T3: Instructor -> sp_Users_Manage        expected: Error 229
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY EXEC dbo.sp_Users_Manage @UserID = @inst, @Action = N'List'; PRINT 'T3 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T3 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T4: Admin -> sp_Users_Manage List        expected: 10 users
EXECUTE AS USER = N'u_SRMS_Admin';
BEGIN TRY EXEC dbo.sp_Users_Manage @UserID = @admin, @Action = N'List'; END TRY
BEGIN CATCH PRINT CONCAT('T4 FAIL Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T5: Guest -> sp_Course_PublicInfo        expected: 3 courses
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY EXEC dbo.sp_Course_PublicInfo @UserID = @guest; END TRY
BEGIN CATCH PRINT CONCAT('T5 FAIL Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T6: Guest -> sp_Profile_View             expected: Error 229
EXECUTE AS USER = N'u_SRMS_Guest';
BEGIN TRY EXEC dbo.sp_Profile_View @UserID = @guest; PRINT 'T6 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T6 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T7: Student1 -> sp_Attendance_View       expected: own attendance only
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY EXEC dbo.sp_Attendance_View @UserID = @s1; END TRY
BEGIN CATCH PRINT CONCAT('T7 FAIL Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T8: Student -> direct SELECT on Grades   expected: Error 229
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY SELECT * FROM dbo.Grades; PRINT 'T8 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T8 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T9: Student connection sends Admin's UserID   expected: Error 50001
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY EXEC dbo.sp_Grades_View @UserID = @admin; PRINT 'T9 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T9 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T10: Student1 -> sp_Grades_View          expected: published grades only
EXECUTE AS USER = N'u_SRMS_Student';
BEGIN TRY EXEC dbo.sp_Grades_View @UserID = @s1; END TRY
BEGIN CATCH PRINT CONCAT('T10 FAIL Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T11: TA edits attendance of course 103 (not assigned)   expected: Error 50001
EXECUTE AS USER = N'u_SRMS_TA';
BEGIN TRY EXEC dbo.sp_Attendance_Edit @UserID = @ta, @StudentID = 1001, @CourseID = 103, @Status = 1; PRINT 'T11 FAIL: allowed'; END TRY
BEGIN CATCH PRINT CONCAT('T11 Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;

-- T12: Instructor enters a grade in own course   expected: OK (then restored to 80)
EXECUTE AS USER = N'u_SRMS_Instructor';
BEGIN TRY EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 81, @Published = 1; PRINT 'T12 OK: grade updated'; END TRY
BEGIN CATCH PRINT CONCAT('T12 FAIL Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE()); END CATCH
REVERT;
SELECT StudentID, CourseID, GradeValue FROM dbo.Grades WHERE StudentID = 1001 AND CourseID = 101;
EXECUTE AS USER = N'u_SRMS_Instructor';
EXEC dbo.sp_Grades_Edit @UserID = @inst, @StudentID = 1001, @CourseID = 101, @GradeValue = 80, @Published = 1;
REVERT;
GO