# Access Control (RBAC) - Module 02

Owner: Alaa. Files: `sql/02_rbac.sql` (includes Part B, role requests), `sql/tests/02_rbac_tests.sql`, `sql/tests/02_rbac_permissions_demo.sql`.
Run order: `01_schema`, `02_rbac`, `99_seed_data`, `03_mls`, `03a`, `03b`, `04_inference`, `05_flow_control`, `06_encryption`. The tests run after `03b`. The script can be run more than once.

## 1. Design in one paragraph

The database has five roles. No role can read or write the tables directly (`DENY` on the `dbo` schema). Every operation goes through a stored procedure, and every procedure calls `sp_Rbac_Check` first. `sp_Rbac_Check` reads the role from `dbo.Users` (never from the GUI), checks that the connection really belongs to that role, and checks the permission in `dbo.Permissions`. Procedures can still read the tables because of ownership chaining.

## 2. Logins, users and roles

| Login | Database user | Role |
|---|---|---|
| srms_admin | u_SRMS_Admin | SRMS_Admin |
| srms_instructor | u_SRMS_Instructor | SRMS_Instructor |
| srms_ta | u_SRMS_TA | SRMS_TA |
| srms_student | u_SRMS_Student | SRMS_Student |
| srms_guest | u_SRMS_Guest | SRMS_Guest |

SQL authentication only (the server runs in Docker on Linux). Real application users are rows in `dbo.Users`.

Development passwords (experimental only, written in `02_rbac.sql`, created with `CHECK_POLICY = OFF`): srms_admin `Admin@1234`, srms_instructor `Instructor@1234`, srms_ta `Ta@1234`, srms_student `Student@1234`, srms_guest `Guest@1234`. The repository must stay Private.

## 3. Permission matrix

| Permission | Admin | Instructor | TA | Student | Guest |
|---|---|---|---|---|---|
| Course_PublicInfo | yes | yes | yes | yes | yes |
| Profile_View | yes | yes | yes | yes | no |
| Profile_Edit | yes | yes | yes | no | no |
| Grades_View | yes | yes | no | yes (own, published) | no |
| Grades_Edit | yes | yes | no | no | no |
| Attendance_View | yes | yes | yes | yes | no |
| Attendance_Edit | yes | yes | yes | no | no |
| Students_View | yes | yes (own courses) | yes (assigned courses) | no | no |
| Grades_Average | yes | yes | no | yes | no |
| Students_ViewAssigned | no | no | yes | no | no |
| Grades_ViewPublished | no | no | no | yes | no |
| Users_Manage | yes | no | no | no | no |
| RoleRequest_Submit | no | no | yes | yes | no |

Row-level scope is applied inside the procedures: a Student sees only their own rows, an Instructor only the courses they teach, a TA only the courses assigned to them.

## 4. Procedures

| Procedure | What it does |
|---|---|
| sp_Rbac_Check | Central check used by all procedures |
| sp_Course_PublicInfo | Public course information, all roles |
| sp_Profile_View | Own profile |
| sp_Profile_Edit | Instructor or TA edits own name and email |
| sp_Students_View | Students by role scope: Admin all, Instructor own courses, TA assigned courses |
| sp_Grades_View | Grades by role scope |
| sp_Grades_Edit | Insert or update a grade (Instructor: own courses only) |
| sp_Attendance_View | Attendance by role scope, optional course filter |
| sp_Attendance_Edit | Record or edit attendance (Instructor and TA: own courses only) |
| sp_Users_Manage | Admin: List, Add, SetRole, SetClearance, Delete |
| sp_RoleRequest_Submit | Student (to TA) or TA (to Instructor) sends a request, status Pending |
| sp_RoleRequest_MyRequests | The requester sees the status of own requests |
| sp_RoleRequest_ListPending | Admin sees pending requests |
| sp_RoleRequest_Review | Admin approves or denies; the role changes only on approval |

All procedures take `@UserID INT` as the first parameter.

## 5. GRANT, DENY, REVOKE

- `DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo` to all five roles.
- `GRANT EXECUTE` on each procedure to the roles that need it.
- Explicit `DENY EXECUTE` on procedures a role must never run. An explicit `DENY` always wins over a `GRANT`.
- `REVOKE` removes a previous `GRANT` or `DENY` (example at the end of section 7 of `02_rbac.sql`).

## 6. Error codes

| Code | Meaning | Raised by |
|---|---|---|
| 229 | Permission denied | SQL Server itself (DENY) |
| 50001 | RBAC refusal | the procedure (`sp_Rbac_Check` and scope checks) |
| 51002 | Student not enrolled in the course | sp_Grades_Edit, sp_Attendance_Edit |
| 51004 | Attendance record not found | sp_Attendance_Edit |
| 51005 - 51011 | Validation errors for user management | sp_Users_Manage |
| 51012 | Role upgrade not allowed | sp_RoleRequest_Submit |
| 51013 | Reason is required | sp_RoleRequest_Submit |
| 51014 | A pending request already exists | sp_RoleRequest_Submit |
| 51015 | Decision must be Approved or Denied | sp_RoleRequest_Review |
| 51016 | Request not found or already reviewed | sp_RoleRequest_Review |

The 51xxx codes are not in the constants file yet and need to be added by the constants owner.

## 7. Tests

The commented version is for study. The files in `clean/` have no comments and are the ones used in the repo. Expected results: `RBAC_Tests_Expected.md`. The tests change data (T12 and Part B), so after any incomplete run, run `99_seed_data.sql` again.

Run `sql/tests/02_rbac_tests.sql` (select all, then execute). Each test uses `EXECUTE AS USER` and ends with `REVERT`.

| # | Case | Expected |
|---|---|---|
| 1 | Student calls sp_Grades_Edit | Error 229 |
| 2 | TA calls sp_Grades_View | Error 229 |
| 3 | Instructor calls sp_Users_Manage | Error 229 |
| 4 | Admin calls sp_Users_Manage List | 10 users |
| 5 | Guest calls sp_Course_PublicInfo | 3 courses |
| 6 | Guest calls sp_Profile_View | Error 229 |
| 7 | Student1 calls sp_Attendance_View | own rows only |
| 8 | Student runs SELECT on Grades directly | Error 229 |
| 9 | Student connection sends the Admin UserID | Error 50001 |
| 10 | Student1 calls sp_Grades_View | own published grades only |
| 11 | TA edits attendance of an unassigned course | Error 50001 |
| 12 | Instructor enters a grade in own course | success |

All 12 passed on the seed data. Tests 13 to 21 cover Part B (role requests), and tests 22 to 25 cover sp_Students_View. Screenshots: add them under `docs/screenshots/`.

## 8. Notes for the GUI

- Error range owned by this module: 50001 and 51002 to 51016.
- Send `@UserID` of the logged-in user as the first parameter of every procedure.
- Show or hide screens by role, but never rely on that for security. The database enforces it.
- Connect with the login that matches the user's role (for example `srms_student` for a Student).

## 9. Open points

- Owner of `sp_Auth_Login`.
- An approved upgrade changes only `Users.Role`. It does not set `TAID` or `InstructorID`, so a newly approved TA or Instructor has no course scope until an Admin links them.
