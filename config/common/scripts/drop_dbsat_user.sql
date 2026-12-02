--------------------------------------------------------------------------------
-- OraDBA - Oracle Database Infrastructure and Security, 5630 Muri, Switzerland
--------------------------------------------------------------------------------
--  Name......: drop_dbsat_user.sql
--  Author....: Stefan Oehrli (oes) stefan.oehrli@oradba.ch
--  Editor....: Stefan Oehrli
--  Date......: 2026.12.02
--  Revision..: v1.0.0
--  Purpose...: Rollback of create_dbsat_user.sql: revoke every grant of the
--              DBSAT collector account, drop it and verify it is gone.
--  Notes.....: - Execute in the PDB of the assessment as SYSDBA.
--              - &1 user name (default DBSAT_USER).
--              - Revokes the list of create_dbsat_user.sql (keep both in
--                sync) plus DV_SECANALYST; each revoke is reported, one that
--                was not granted is named (ORA-01927 / ORA-01951), others as
--                WARN. Privileges left over after the list are named before
--                the drop - a grant the list does not know is not hidden.
--              - A missing account is reported, not an error (idempotent).
--              - Guard: refuses (ORA-20011) SYS, SYSTEM, PDBADMIN and every
--                account with ORACLE_MAINTAINED = 'Y'.
--  License...: Apache License Version 2.0, January 2004 as shown
--              at http://www.apache.org/licenses/
--------------------------------------------------------------------------------

-- Fail fast in automation -----------------------------------------------------
WHENEVER SQLERROR EXIT SQL.SQLCODE

SET FEEDBACK OFF
SET VERIFY OFF
COLUMN 1 NEW_VALUE 1 NOPRINT
SELECT '' "1" FROM dual WHERE ROWNUM = 0;
DEFINE _USER = &1 DBSAT_USER
SET FEEDBACK ON

PROMPT - Remove DBSAT collector account &_USER
DECLARE
  l_user  VARCHAR2(128) := DBMS_ASSERT.SIMPLE_SQL_NAME(UPPER('&&_USER'));
  l_count PLS_INTEGER;
  l_maint VARCHAR2(1);
  TYPE t_list IS TABLE OF VARCHAR2(200);
  -- keep in sync with create_dbsat_user.sql (DV_SECANALYST last)
  l_grants t_list := t_list(
    'CREATE SESSION',
    'SELECT_CATALOG_ROLE',
    'SELECT ON sys.registry$history',
    'SELECT ON sys.dba_users_with_defpwd',
    'SELECT ON audsys.aud$unified',
    'AUDIT_VIEWER',
    'CAPTURE_ADMIN',
    'SELECT ON sys.dba_audit_mgmt_config_params',
    'SELECT ON ctxsys.ctx_indexes',
    'READ ON sys.dba_credentials',
    'EXECUTE ON sys.dbms_sql',
    'SELECT ON sys.link$',
    'SELECT ON sys.dba_audit_mgmt_cleanup_jobs',
    'DV_SECANALYST');
BEGIN
  SELECT COUNT(*), MAX(oracle_maintained) INTO l_count, l_maint
    FROM dba_users WHERE username = l_user;
  IF l_user IN ('SYS', 'SYSTEM', 'PDBADMIN') OR l_maint = 'Y' THEN
    RAISE_APPLICATION_ERROR(-20011, 'drop_dbsat_user.sql: refused to drop ' || l_user
      || ' (SYS, SYSTEM, PDBADMIN or Oracle-maintained)');
  END IF;
  IF l_count = 0 THEN
    dbms_output.put_line('- user ' || l_user || ' does not exist - nothing to remove');
    RETURN;
  END IF;
  FOR i IN 1 .. l_grants.COUNT LOOP
    BEGIN
      EXECUTE IMMEDIATE 'REVOKE ' || l_grants(i) || ' FROM ' || l_user;
      dbms_output.put_line('- revoked ' || l_grants(i));
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE IN (-1927, -1951, -1952, -1919) THEN
          dbms_output.put_line('- not granted: ' || l_grants(i));
        ELSE
          dbms_output.put_line('- WARN: REVOKE ' || l_grants(i) || ' failed: ' || SQLERRM);
        END IF;
    END;
  END LOOP;
  -- whatever is left was not granted by create_dbsat_user.sql: name it
  FOR r IN (SELECT 'ROLE ' || granted_role AS p FROM dba_role_privs WHERE grantee = l_user
            UNION ALL
            SELECT 'SYSPRIV ' || privilege FROM dba_sys_privs WHERE grantee = l_user
            UNION ALL
            SELECT 'OBJPRIV ' || privilege || ' ON ' || owner || '.' || table_name
              FROM dba_tab_privs WHERE grantee = l_user) LOOP
    dbms_output.put_line('- WARN: still granted (not in the list, removed with the account): ' || r.p);
  END LOOP;
  EXECUTE IMMEDIATE 'DROP USER ' || l_user || ' CASCADE';
  dbms_output.put_line('- dropped user ' || l_user);
END;
/

PROMPT - Verify: &_USER and its grants are gone (expect no rows)
COL what FOR A60
SELECT 'USER ' || username AS what FROM dba_users WHERE username = UPPER('&_USER')
UNION ALL
SELECT 'GRANTEE ' || grantee FROM dba_tab_privs WHERE grantee = UPPER('&_USER')
UNION ALL
SELECT 'GRANTEE ' || grantee FROM dba_role_privs WHERE grantee = UPPER('&_USER');
-- EOF -------------------------------------------------------------------------
