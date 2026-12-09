CREATE DATABASE SRMS_DB;
GO

USE SRMS_DB;
GO

IF OBJECT_ID('dbo.RoleRequests', 'U') IS NOT NULL
    DROP TABLE dbo.RoleRequests;
IF OBJECT_ID('dbo.Attendance', 'U') IS NOT NULL
    DROP TABLE dbo.Attendance;
IF OBJECT_ID('dbo.Grades', 'U') IS NOT NULL
    DROP TABLE dbo.Grades;
IF OBJECT_ID('dbo.TA_Courses', 'U') IS NOT NULL
    DROP TABLE dbo.TA_Courses;
IF OBJECT_ID('dbo.Enrollments', 'U') IS NOT NULL
    DROP TABLE dbo.Enrollments;
IF OBJECT_ID('dbo.Users', 'U') IS NOT NULL
    DROP TABLE dbo.Users;
IF OBJECT_ID('dbo.Courses', 'U') IS NOT NULL
    DROP TABLE dbo.Courses;
IF OBJECT_ID('dbo.TAs', 'U') IS NOT NULL
    DROP TABLE dbo.TAs;
IF OBJECT_ID('dbo.Instructors', 'U') IS NOT NULL
    DROP TABLE dbo.Instructors;
IF OBJECT_ID('dbo.Students', 'U') IS NOT NULL
    DROP TABLE dbo.Students;
IF OBJECT_ID('dbo.TableClassification', 'U') IS NOT NULL
    DROP TABLE dbo.TableClassification;
GO

CREATE TABLE dbo.Students (
    StudentID INT PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(100) NOT NULL,
    Phone NVARCHAR(20),
    DOB DATE,
    Department NVARCHAR(50),
    ClearanceLevel INT NOT NULL DEFAULT 1 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.Instructors (
    InstructorID INT PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(100) NOT NULL,
    ClearanceLevel INT NOT NULL DEFAULT 1 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.TAs (
    TAID INT PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(100) NOT NULL,
    ClearanceLevel INT NOT NULL DEFAULT 1 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.Courses (
    CourseID INT PRIMARY KEY,
    CourseName NVARCHAR(100) NOT NULL,
    Description NVARCHAR(MAX),
    PublicInfo NVARCHAR(MAX),
    InstructorID INT REFERENCES dbo.Instructors(InstructorID),
    ClearanceLevel INT NOT NULL DEFAULT 0 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.Enrollments (
    EnrollmentID INT PRIMARY KEY,
    StudentID INT NOT NULL REFERENCES dbo.Students(StudentID),
    CourseID INT NOT NULL REFERENCES dbo.Courses(CourseID)
);
GO

CREATE TABLE dbo.TA_Courses (
    TACourseID INT PRIMARY KEY,
    TAID INT NOT NULL REFERENCES dbo.TAs(TAID),
    CourseID INT NOT NULL REFERENCES dbo.Courses(CourseID)
);
GO

CREATE TABLE dbo.Grades (
    GradeID INT PRIMARY KEY,
    StudentID INT NOT NULL REFERENCES dbo.Students(StudentID),
    CourseID INT NOT NULL REFERENCES dbo.Courses(CourseID),
    GradeValue DECIMAL(5,2) NOT NULL CHECK (GradeValue >= 0 AND GradeValue <= 100),
    DateEntered DATETIME NOT NULL,
    Published BIT NOT NULL DEFAULT 0,
    ClearanceLevel INT NOT NULL DEFAULT 2 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.Attendance (
    AttendanceID INT PRIMARY KEY,
    StudentID INT NOT NULL REFERENCES dbo.Students(StudentID),
    CourseID INT NOT NULL REFERENCES dbo.Courses(CourseID),
    Status BIT NOT NULL,
    DateRecorded DATETIME NOT NULL,
    ClearanceLevel INT NOT NULL DEFAULT 2 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3)
);
GO

CREATE TABLE dbo.Users (
    UserID INT PRIMARY KEY,
    Username NVARCHAR(50) NOT NULL UNIQUE,
    PasswordHash VARBINARY(256) NOT NULL,
    Role NVARCHAR(20) NOT NULL CHECK (Role = 'Admin' OR Role = 'Instructor' OR Role = 'TA' OR Role = 'Student' OR Role = 'Guest'),
    ClearanceLevel INT NOT NULL DEFAULT 0 CHECK (ClearanceLevel >= 0 AND ClearanceLevel <= 3),
    StudentID INT REFERENCES dbo.Students(StudentID),
    InstructorID INT REFERENCES dbo.Instructors(InstructorID),
    TAID INT REFERENCES dbo.TAs(TAID)
);
GO

CREATE TABLE dbo.RoleRequests (
    RequestID INT PRIMARY KEY,
    UserID INT NOT NULL REFERENCES dbo.Users(UserID),
    CurrentRole NVARCHAR(20) NOT NULL,
    RequestedRole NVARCHAR(20) NOT NULL,
    Reason NVARCHAR(500) NOT NULL,
    Comments NVARCHAR(500),
    Status NVARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK (Status = 'Pending' OR Status = 'Approved' OR Status = 'Denied'),
    RequestDate DATETIME NOT NULL,
    ReviewedBy INT REFERENCES dbo.Users(UserID),
    ReviewDate DATETIME
);
GO

CREATE TABLE dbo.TableClassification (
    TableName NVARCHAR(50) PRIMARY KEY,
    ClassificationLevel INT NOT NULL CHECK (ClassificationLevel >= 0 AND ClassificationLevel <= 3)
);
GO

INSERT INTO dbo.TableClassification (TableName, ClassificationLevel) VALUES
('Students', 1),
('Instructors', 1),
('TAs', 1),
('Courses', 0),
('Grades', 2),
('Attendance', 2),
('Users', 3);
GO
