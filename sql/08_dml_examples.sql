whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
set autocommit off
set serveroutput on
column agent_name format a34
column contact_number format a20

@@require_owner.sql

savepoint before_dml_demo;

variable demo_agent number

prompt INSERT an unreferenced fictional agent
begin
    insert into agent (agent_name,contact_number) values ('WIA2001 Fictional DML Agent',null)
        returning agent_id into :demo_agent;
    insert into audit_log (staff_id,table_name,record_id,column_name,action_type,new_value)
    values (1,'AGENT',to_char(:demo_agent,'TM9'),'AGENT_NAME','INSERT','WIA2001 Fictional DML Agent');
end;
/

prompt UPDATE the same agent's fictional contact
update agent set contact_number = 'DEMO-CONTACT' where agent_id = :demo_agent;

select agent_name, contact_number from agent where agent_id = :demo_agent;

declare
    updated_rows number;
begin
    select count(*) into updated_rows from agent
     where agent_id = :demo_agent and contact_number = 'DEMO-CONTACT';
    if updated_rows <> 1 then raise_application_error(-20291,'The demo agent contact was not updated.'); end if;
    insert into audit_log (staff_id,table_name,record_id,column_name,action_type,new_value)
    values (1,'AGENT',to_char(:demo_agent,'TM9'),'CONTACT_NUMBER','UPDATE','DEMO-CONTACT');
end;
/

prompt DELETE the same agent if it has no references
delete from agent a where a.agent_id = :demo_agent
   and not exists (select 1 from booking b where b.agent_id = a.agent_id);

declare
    demo_rows number;
    audit_rows number;
begin
    select count(*) into demo_rows from agent where agent_id = :demo_agent;
    if demo_rows <> 0 then raise_application_error(-20291,'The unreferenced demo agent was not deleted.'); end if;
    insert into audit_log (staff_id,table_name,record_id,column_name,action_type,old_value)
    values (1,'AGENT',to_char(:demo_agent,'TM9'),'AGENT_NAME','DELETE','WIA2001 Fictional DML Agent');
    select count(*) into audit_rows from audit_log
     where table_name = 'AGENT' and record_id = to_char(:demo_agent,'TM9') and staff_id = 1;
    if audit_rows <> 3 then raise_application_error(-20291,'Expected three agent audit events.'); end if;
    dbms_output.put_line('PASS DML: fictional agent inserted, updated, deleted and audited.');
end;
/

rollback to before_dml_demo;
exit success rollback
