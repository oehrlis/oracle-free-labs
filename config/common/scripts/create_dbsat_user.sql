--------------------------------------------------------------------------------
-- OraDBA - Oracle Database Infrastructure and Security, 5630 Muri, Switzerland
--------------------------------------------------------------------------------
--  Name......: create_dbsat_user.sql
--  Author....: Stefan Oehrli (oes) stefan.oehrli@oradba.ch
--  Editor....: Stefan Oehrli
--  Date......: 2026.12.02
--  Revision..: v1.2.0
--  Purpose...: Create a dedicated, minimally privileged account for the DBSAT
--              collector (instead of SYS).
--  Notes.....: - Execute in the PDB to assess as SYSDBA (pair with require_pdb.sql).
--              - &1 user name, &2 password (from the environment, see
--                run_sql_script.sh -e).
--              - Privilege list after the DBSAT 26.1 User Guide (December
--                2026), "Collector Prerequisites" and its sample script, plus
--                SELECT ON sys.link$: the collector query
--                db_link_legacy_password reads it (ORA-01031 on 19c without,
--                measured 2026-12-02; not in the guide) and SELECT ON
--                sys.dba_audit_mgmt_cleanup_jobs (query audit_cleanup_jobs,
--                rule AUDIT.CLEANUPJOBS - missing without it, not in the
--                guide). Note: SELECT ON sys.link$ makes DBSAT report the
--                collector itself under PRIV.ACCESSVERIFIERS (High) - the
--                account is short-lived. The list also serves
--                DBSAT 4.x. Each grant is reported; a grant that fails is
--                named as WARN, not hidden.
--              - DV_SECANALYST only with Database Vault enabled (the guide:
--                granted by DV_OWNER - as SYSDBA it fails then and is named
--                as WARN). Without DV it is skipped and reported.
--              - Rollback: drop_dbsat_user.sql revokes the same list
--                (keep both lists in sync) and drops the account.
--              - Idempotent: an existing account is dropped and reported.
--              - Guard: refuses (ORA-20011, nothing dropped) SYS, SYSTEM,
--                PDBADMIN and every account with ORACLE_MAINTAINED = 'Y'.
--  License...: Apache License Version 2.0, January 2004 as shown
--              at http://www.apache.org/licenses/
--------------------------------------------------------------------------------

-- Fail fast in automation -----------------------------------------------------
WHENEVER SQLERROR EXIT SQL.SQLCODE

SET FEEDBACK OFF
SET VERIFY OFF
COLUMN 1 NEW_VALUE 1 NOPRINT
COLUMN 2 NEW_VALUE 2 NOPRINT
SELECT '' "1" FROM dual WHERE ROWNUM = 0;
SELECT '' "2" FROM dual WHERE ROWNUM = 0;
DEFINE _USER = &1 DBSAT_USER
DEFINE _PWD  = "&2"
SET FEEDBACK ON

PROMPT - Create DBSAT collector account &_USER
DECLARE
  l_user  VARCHAR2(128) := DBMS_ASSERT.SIMPLE_SQL_NAME(UPPER('&&_USER'));
  l_count PLS_INTEGER;
  l_maint VARCHAR2(1);
  TYPE t_list IS TABLE OF VARCHAR2(200);
  l_dv    VARCHAR2(64);
  -- keep in sync with drop_dbsat_user.sql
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
    'SELECT ON sys.dba_audit_mgmt_cleanup_jobs');
BEGIN
  IF '&&_PWD' IS NULL THEN
    RAISE_APPLICATION_ERROR(-20010, 'create_dbsat_user.sql: password parameter is empty');
  END IF;
  SELECT COUNT(*), MAX(oracle_maintained) INTO l_count, l_maint
    FROM dba_users WHERE username = l_user;
  -- the account is dropped below: never a built-in or Oracle-maintained one
  IF l_user IN ('SYS', 'SYSTEM', 'PDBADMIN') OR l_maint = 'Y' THEN
    RAISE_APPLICATION_ERROR(-20011, 'create_dbsat_user.sql: refused to drop and recreate ' || l_user
      || ' (SYS, SYSTEM, PDBADMIN or Oracle-maintained) - use a dedicated account');
  END IF;
  IF l_count > 0 THEN
    EXECUTE IMMEDIATE 'DROP USER ' || l_user || ' CASCADE';
    dbms_output.put_line('- dropped existing user ' || l_user);
  END IF;
  EXECUTE IMMEDIATE 'CREATE USER ' || l_user || ' IDENTIFIED BY "&&_PWD"';
  dbms_output.put_line('- created user ' || l_user);
  FOR i IN 1 .. l_grants.COUNT LOOP
    BEGIN
      EXECUTE IMMEDIATE 'GRANT ' || l_grants(i) || ' TO ' || l_user;
      dbms_output.put_line('- granted ' || l_grants(i));
    EXCEPTION
      WHEN OTHERS THEN
        dbms_output.put_line('- WARN: GRANT ' || l_grants(i) || ' failed: ' || SQLERRM);
    END;
  END LOOP;
  -- Database Vault: DV_SECANALYST only where DV is enabled
  BEGIN
    EXECUTE IMMEDIATE q'[SELECT MAX(status) FROM dba_dv_status WHERE name = 'DV_ENABLE_STATUS']' INTO l_dv;
  EXCEPTION
    WHEN OTHERS THEN l_dv := NULL;
  END;
  IF l_dv = 'TRUE' THEN
    BEGIN
      EXECUTE IMMEDIATE 'GRANT DV_SECANALYST TO ' || l_user;
      dbms_output.put_line('- granted DV_SECANALYST (Database Vault enabled)');
    EXCEPTION
      WHEN OTHERS THEN
        dbms_output.put_line('- WARN: GRANT DV_SECANALYST failed (Database Vault enabled - grant it as DV_OWNER): ' || SQLERRM);
    END;
  ELSE
    dbms_output.put_line('- DV_SECANALYST not granted: Database Vault not enabled (status ' || NVL(l_dv, 'unknown') || ')');
  END IF;
END;
/

PROMPT - Privileges of &_USER
COL privilege FOR A40
SELECT 'ROLE' AS kind, granted_role AS privilege FROM dba_role_privs WHERE grantee = UPPER('&_USER')
UNION ALL
SELECT 'SYSPRIV', privilege FROM dba_sys_privs WHERE grantee = UPPER('&_USER')
UNION ALL
SELECT 'OBJPRIV', privilege || ' ON ' || owner || '.' || table_name FROM dba_tab_privs WHERE grantee = UPPER('&_USER')
 ORDER BY 1, 2;
-- EOF -------------------------------------------------------------------------
