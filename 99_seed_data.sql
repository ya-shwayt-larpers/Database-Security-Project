USE SRMS_DB;
GO
DELETE FROM dbo.RoleRequests WHERE 1 = 1;
DELETE FROM dbo.Attendance   WHERE 1 = 1;
DELETE FROM dbo.Grades       WHERE 1 = 1;
DELETE FROM dbo.TA_Courses   WHERE 1 = 1;
DELETE FROM dbo.Enrollments  WHERE 1 = 1;
DELETE FROM dbo.Users        WHERE 1 = 1;
DELETE FROM dbo.Courses      WHERE 1 = 1;
DELETE FROM dbo.TAs          WHERE 1 = 1;
DELETE FROM dbo.Instructors  WHERE 1 = 1;
DELETE FROM dbo.Students     WHERE 1 = 1;
GO

INSERT INTO dbo.Students (StudentID, FullName, Email, Phone, DOB, Department, ClearanceLevel) VALUES
(1001, 'Ali', 'ali@srms.test', '01000000001', '2004-03-15', 'Computer Science', 1),
(1002, 'Sara', 'sara@srms.test', '01000000002', '2004-07-22', 'Computer Science', 1),
(1003, 'Omar', 'omar@srms.test', '01000000003', '2003-11-05', 'Computer Science', 1),
(1004, 'Nada', 'nada@srms.test', '01000000004', '2004-01-30', 'Artificial Intelligence', 1),
(1005, 'Hassan', 'hassan@srms.test', '01000000005', '2004-09-12', 'Artificial Intelligence', 1),
(1006, 'Emad', 'emad@srms.test', '01000000006', '2003-12-18', 'Artificial Intelligence', 1);
GO

INSERT INTO dbo.Instructors (InstructorID, FullName, Email, ClearanceLevel) VALUES
(2001, 'Ahmed', 'ahmed@srms.test', 1);
GO

INSERT INTO dbo.TAs (TAID, FullName, Email, ClearanceLevel) VALUES
(3001, 'Asser', 'asser@srms.test', 1);
GO

INSERT INTO dbo.Courses (CourseID, CourseName, Description, PublicInfo, InstructorID, ClearanceLevel) VALUES
(101, 'DB101 - Database Systems', 'Introduction to relational databases, SQL and database design.', 'Open to all departments. Lectures twice a week and a practical lab every week.', 2001, 0),
(102, 'DSC303 - Database Security', 'Threats, access control, inference control, flow control and encryption.', 'Covers access control models and security models. Includes a term project.', 2001, 0),
(103, 'PLSQL - PL/SQL Programming', 'Blocks, loops, procedures and basic procedural programming for databases.', 'Hands-on lab course. Basic SQL knowledge recommended.', 2001, 0);
GO

SET IDENTITY_INSERT dbo.Enrollments ON;
INSERT INTO dbo.Enrollments (EnrollmentID, StudentID, CourseID) VALUES
(1, 1001, 101),
(2, 1002, 101),
(3, 1003, 101),
(4, 1004, 101),
(5, 1005, 101),
(6, 1006, 101),
(7, 1001, 102),
(8, 1002, 102),
(9, 1003, 102),
(10, 1004, 102),
(11, 1005, 103),
(12, 1006, 103);
SET IDENTITY_INSERT dbo.Enrollments OFF;
GO

SET IDENTITY_INSERT dbo.TA_Courses ON;
INSERT INTO dbo.TA_Courses (TACourseID, TAID, CourseID) VALUES
(1, 3001, 101),
(2, 3001, 102);
SET IDENTITY_INSERT dbo.TA_Courses OFF;
GO

SET IDENTITY_INSERT dbo.Grades ON;
INSERT INTO dbo.Grades (GradeID, StudentID, CourseID, GradeValue, DateEntered, Published, ClearanceLevel) VALUES
(1, 1001, 101, 80.00, '2026-11-15T10:00:00', 1, 2),
(2, 1002, 101, 90.00, '2026-11-15T10:00:00', 1, 2),
(3, 1003, 101, 70.00, '2026-11-15T10:00:00', 0, 2),
(4, 1004, 101, 100.00, '2026-11-15T10:00:00', 1, 2),
(5, 1005, 101, 88.00, '2026-11-15T10:00:00', 0, 2),
(6, 1006, 101, 75.00, '2026-11-15T10:00:00', 1, 2),
(7, 1001, 102, 85.00, '2026-11-20T11:00:00', 1, 2),
(8, 1002, 102, 92.00, '2026-11-20T11:00:00', 0, 2),
(9, 1003, 102, 68.00, '2026-11-20T11:00:00', 1, 2),
(10, 1004, 102, 95.00, '2026-11-20T11:00:00', 0, 2),
(11, 1005, 103, 78.00, '2026-11-22T12:00:00', 1, 2),
(12, 1006, 103, 82.00, '2026-11-22T12:00:00', 0, 2);
SET IDENTITY_INSERT dbo.Grades OFF;
GO

SET IDENTITY_INSERT dbo.Attendance ON;
INSERT INTO dbo.Attendance (AttendanceID, StudentID, CourseID, Status, DateRecorded, ClearanceLevel) VALUES
(1, 1001, 101, 1, '2026-10-04T09:00:00', 2),
(2, 1001, 101, 1, '2026-10-11T09:00:00', 2),
(3, 1001, 101, 0, '2026-10-18T09:00:00', 2),
(4, 1002, 101, 1, '2026-10-04T09:00:00', 2),
(5, 1002, 101, 0, '2026-10-11T09:00:00', 2),
(6, 1002, 101, 1, '2026-10-18T09:00:00', 2),
(7, 1003, 101, 0, '2026-10-04T09:00:00', 2),
(8, 1003, 101, 1, '2026-10-11T09:00:00', 2),
(9, 1003, 101, 1, '2026-10-18T09:00:00', 2),
(10, 1004, 101, 1, '2026-10-04T09:00:00', 2),
(11, 1004, 101, 1, '2026-10-11T09:00:00', 2),
(12, 1004, 101, 1, '2026-10-18T09:00:00', 2),
(13, 1005, 101, 1, '2026-10-04T09:00:00', 2),
(14, 1005, 101, 1, '2026-10-11T09:00:00', 2),
(15, 1005, 101, 0, '2026-10-18T09:00:00', 2),
(16, 1006, 101, 1, '2026-10-04T09:00:00', 2),
(17, 1006, 101, 0, '2026-10-11T09:00:00', 2),
(18, 1006, 101, 1, '2026-10-18T09:00:00', 2),
(19, 1001, 102, 1, '2026-10-04T09:00:00', 2),
(20, 1001, 102, 1, '2026-10-11T09:00:00', 2),
(21, 1001, 102, 0, '2026-10-18T09:00:00', 2),
(22, 1002, 102, 1, '2026-10-04T09:00:00', 2),
(23, 1002, 102, 0, '2026-10-11T09:00:00', 2),
(24, 1002, 102, 1, '2026-10-18T09:00:00', 2),
(25, 1003, 102, 0, '2026-10-04T09:00:00', 2),
(26, 1003, 102, 1, '2026-10-11T09:00:00', 2),
(27, 1003, 102, 1, '2026-10-18T09:00:00', 2),
(28, 1004, 102, 1, '2026-10-04T09:00:00', 2),
(29, 1004, 102, 1, '2026-10-11T09:00:00', 2),
(30, 1004, 102, 1, '2026-10-18T09:00:00', 2),
(31, 1005, 103, 1, '2026-10-04T09:00:00', 2),
(32, 1005, 103, 1, '2026-10-11T09:00:00', 2),
(33, 1005, 103, 0, '2026-10-18T09:00:00', 2),
(34, 1006, 103, 1, '2026-10-04T09:00:00', 2),
(35, 1006, 103, 0, '2026-10-11T09:00:00', 2),
(36, 1006, 103, 1, '2026-10-18T09:00:00', 2);
SET IDENTITY_INSERT dbo.Attendance OFF;
GO

SET IDENTITY_INSERT dbo.Users ON;
INSERT INTO dbo.Users (UserID, Username, PasswordHash, Role, ClearanceLevel, StudentID, InstructorID, TAID) VALUES
(1, 'admin1', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Admin', 3, NULL, NULL, NULL),
(2, 'instructor1', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Instructor', 2, NULL, 2001, NULL),
(3, 'ta1', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'TA', 2, NULL, NULL, 3001),
(4, 'student1', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1001, NULL, NULL),
(5, 'student2', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1002, NULL, NULL),
(6, 'student3', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1003, NULL, NULL),
(7, 'student4', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1004, NULL, NULL),
(8, 'student5', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1005, NULL, NULL),
(9, 'student6', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Student', 2, 1006, NULL, NULL),
(10, 'guest1', 0xA6F325DA78CF744CC4A4E9AADB7F490C13BAB188A42835EB9292B9D07FFCDBA5, 'Guest', 0, NULL, NULL, NULL);
SET IDENTITY_INSERT dbo.Users OFF;
GO

SELECT COUNT(*) AS n
FROM dbo.Students;
SELECT COUNT(*) AS n
FROM dbo.Instructors;
SELECT COUNT(*) AS n
FROM dbo.TAs;
SELECT COUNT(*) AS n
FROM dbo.Courses;
SELECT COUNT(*) AS n
FROM dbo.Enrollments;
SELECT COUNT(*) AS n
FROM dbo.TA_Courses;
SELECT COUNT(*) AS n
FROM dbo.Grades;
SELECT COUNT(*) AS n
FROM dbo.Attendance;
SELECT COUNT(*) AS n
FROM dbo.Users;
GO
