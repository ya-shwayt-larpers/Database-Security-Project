# MLS module (Bell-LaPadula) - SRMS_DB

STATUS: code reviewed (static checks only). NOT executed on SQL Server - no SQL Server was available
while writing it. Run 03c and 03f on your machine; their PASS/FAIL columns are computed at run time.

## Idea
* No Read Up  : 28 real `CREATE VIEW`s (7 tables x 4 clearance levels, Section 8 approach) + `sp_MLS_EnforceReadTable`.
* The RBAC procedures read through the view of the caller's clearance. `@Clearance` comes from `sp_Rbac_Check`
  (reads dbo.Users and refuses a connection whose SQL role does not match the user's role) - never from a parameter.
* No Write Down (bonus), two phases:
  Phase 1 = Permission Matrix mode (switch OFF, all GRANTs of 02_rbac.sql)  ->  Phase 2 = 03d (4 REVOKEs + switch ON).
* Roles keep DENY SELECT/INSERT/UPDATE/DELETE on SCHEMA::dbo (02_rbac.sql) and now also DENY SELECT on each MLS view.
  Procedures reach tables/views by ownership chaining (all owned by dbo); nothing MLS is granted to any role.

## Exact execution order (sysadmin / dbo, each file: Ctrl+A then F5)
| # | File | Needs | Result |
|---|---|---|---|
| 1 | 01_schema.sql | - | tables, TableClassification |
| 2 | 02_rbac.sql (Alaa) | 1 | roles, users, Permissions, 8 procedures, GRANT/DENY |
| 3 | 99_seed_data.sql | 1 | seed data (admin1 ... guest1) |
| 4 | 03_mls.sql | 1 | MLS_AuditLog, MLS_Config (OFF), fn_MLS_*, sp_MLS_Enforce* |
| 5 | 03a_mls_views.sql | 4 (fn_MLS_TableLevel), 2 for the DENY part | 28 views + DENY SELECT on them |
| 6 | 03b_mls_rbac_integration.sql | 2, 4, 5 | 8 RBAC procedures now call MLS and read the views |
| 7 | 03c_mls_tests.sql | 1-6 | 93 tests (Permission Matrix mode) |
| 8 | 03f_mls_nwd_before_after_demo.sql | 1-6 | BEFORE -> APPLY -> AFTER, leaves No Write Down ON |
| 9 | 03c_mls_tests.sql again | 8 | same tests, now computed for No Write Down ON |
| 10 | 03e_mls_nwd_restore.sql | 6 | back to Permission Matrix mode |

Alternative to step 8: run 03d_mls_nwd_apply.sql (apply only).
If 02_rbac.sql is run again: run 03a and 03b again (it recreates roles and the original procedures).
Alaa's own regression suite 02_rbac_tests.sql can be run after step 6 and after step 8 (T1-T12 are unchanged).

## Files
| File | Status | Purpose |
|---|---|---|
| 03a_mls_views.sql | NEW | 28 `CREATE OR ALTER VIEW` (MLS_<Table>_PublicView / ConfidentialView / SecretView / TopSecretView), DENY SELECT on them |
| 03_mls.sql | CHANGED | inline functions tvf_MLS_* removed; header/order updated |
| 03b_mls_rbac_integration.sql | CHANGED (regenerated) | RBAC procedures read through the views; diff in 03b_diff_vs_original.txt |
| 03b_diff_vs_original.txt | CHANGED | diff against Alaa's original text |
| 03c_mls_tests.sql | CHANGED (regenerated) | 93 tests for the views, direct-access denial, DENY, both phases |
| 03d / 03e / 03f | unchanged | apply / restore / before-after demo (they only use procedures and permissions) |
| 03r_rollback_to_original_rbac.sql | unchanged | Alaa's original 8 procedures |
| 03z_optional_cleanup_previous_attempt.sql | CHANGED | also drops the old tvf_MLS_* functions |
| original_backup/ | | every earlier version + SHA256SUMS.txt |

## Error numbers
229 SQL Server permission denied | 50001 RBAC | 52001 MLS No Read Up | 52002 MLS No Write Down | 52003 MLS unknown user/object

## Known limits (not changed: other modules)
* The 5 application logins are shared per role and `@UserID` is a parameter, so a student connection can still pass
  another STUDENT's UserID (sp_Rbac_Check only checks the role). The clearance used by MLS is the clearance of that
  UserID. Fixing it needs a mapping between a SQL principal and a UserID (RBAC design, Alaa).
* `sp_Users_Manage` SetRole does not change ClearanceLevel; Part B (02b_role_requests.sql) was not provided.
* Schema has no per-attribute classification, so the views filter rows only (no CASE masking as in Section 8).
