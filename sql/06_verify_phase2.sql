whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
set autocommit off
set serveroutput on size unlimited
set linesize 170

@@require_owner.sql
@@verify_phase2_booking.sql
@@verify_phase2_finance.sql
@@verify_phase2_reports.sql
@@verify_phase2_thresholds.sql

prompt BEST_HOLIDAY Phase 2 verification passed.
exit success rollback
