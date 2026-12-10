whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off

begin
    if sys_context('USERENV','SESSION_USER') <> 'SYS'
       or sys_context('USERENV','ISDBA') <> 'TRUE'
       or sys_context('USERENV','CON_NAME') <> 'CDB$ROOT' then
        raise_application_error(-20000, 'Run as SYSDBA in the disposable database root.');
    end if;
end;
/
alter session set container = FREEPDB1;
grant create procedure, create view to best_holiday;

prompt BEST_HOLIDAY Phase 2 owner grants applied.
exit success rollback
