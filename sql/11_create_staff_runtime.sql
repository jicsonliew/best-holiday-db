-- Run once as SYSDBA. The web app signs in as this account only.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set verify off
set define on

begin
    if sys_context('USERENV','SESSION_USER') <> 'SYS'
       or sys_context('USERENV','ISDBA') <> 'TRUE'
       or sys_context('USERENV','CON_NAME') <> 'CDB$ROOT' then
        raise_application_error(-20000, 'Run as SYSDBA in the disposable database root.');
    end if;
end;
/
alter session set container = FREEPDB1;

declare
    existing_users pls_integer;
begin
    select count(*) into existing_users from dba_users where username = 'BH_STAFF_APP';
    if existing_users <> 0 then raise_application_error(-20301, 'BH_STAFF_APP already exists. Use its local password.'); end if;
end;
/

accept bh_runtime_password char prompt 'New BH_STAFF_APP password: ' hide
create user bh_staff_app identified by "&bh_runtime_password" account lock;
undefine bh_runtime_password
grant create session to bh_staff_app;
@@phase3_runtime_grants.sql
alter user bh_staff_app account unlock;

prompt BH_STAFF_APP created with the Phase 3 runtime privileges.
exit success rollback
