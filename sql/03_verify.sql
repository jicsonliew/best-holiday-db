-- Run against the clean fictional seed. The probes roll back before SQL*Plus exits.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set define off
set autocommit off
set serveroutput on size unlimited
set linesize 160
set pagesize 100
set feedback on

@@require_owner.sql

select sys_context('USERENV', 'SESSION_USER') as schema_name,
       sys_context('USERENV', 'CON_NAME') as pdb_name
  from dual;

@@verify_schema_contract.sql
@@verify_seed_smoke.sql

prompt BEST_HOLIDAY Phase 1 Oracle verification passed.
exit success rollback
