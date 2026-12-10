-- Run as SYSDBA through the local Oracle Free container.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set verify off
set define on

begin
    if sys_context('USERENV', 'SESSION_USER') <> 'SYS'
       or sys_context('USERENV', 'ISDBA') <> 'TRUE'
       or sys_context('USERENV', 'CON_NAME') <> 'CDB$ROOT' then
        raise_application_error(-20000, 'Run as SYSDBA in the disposable database root.');
    end if;
end;
/

alter session set container = FREEPDB1;

declare
    existing_users pls_integer;
begin
    select count(*) into existing_users from dba_users where username = 'BEST_HOLIDAY';
    if existing_users <> 0 then
        raise_application_error(-20001, 'BEST_HOLIDAY already exists. Use the owner scripts or a fresh database.');
    end if;
end;
/

accept bh_password char prompt 'New BEST_HOLIDAY password (see README): ' hide
create user best_holiday identified by "&bh_password"
    default tablespace users temporary tablespace temp quota 64M on users
    account lock;
undefine bh_password

grant create session, create table, create trigger, create sequence to best_holiday;
alter user best_holiday account unlock;

prompt BEST_HOLIDAY schema created in FREEPDB1.
exit success rollback
