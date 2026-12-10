-- Run as SYSDBA in the container root before and after the rollback-only suite.
-- Hash rows in primary-key order so the transcript does not contain fixture fields or hashes of staff passwords.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off

alter session set container = FREEPDB1;
set serveroutput on size unlimited

declare
    table_xml clob;
    row_count number;
    row_total number := 0;
    table_total number := 0;
begin
    for t in (
        select c.table_name,
               listagg(cc.column_name, ',') within group (order by cc.position) as pk
          from dba_constraints c join dba_cons_columns cc
            on cc.owner = c.owner and cc.constraint_name = c.constraint_name
         where c.owner = 'BEST_HOLIDAY' and c.constraint_type = 'P'
         group by c.table_name
         order by c.table_name
    ) loop
        execute immediate 'select count(*) from best_holiday.' || t.table_name into row_count;
        table_xml := dbms_xmlgen.getxml('select * from best_holiday.' || t.table_name || ' order by ' || t.pk);
        dbms_output.put_line(t.table_name || ' ' || row_count || ' ' ||
                             rawtohex(dbms_crypto.hash(table_xml, dbms_crypto.hash_sh256)));
        dbms_lob.freetemporary(table_xml);
        row_total := row_total + row_count;
        table_total := table_total + 1;
    end loop;
    if table_total <> 20 or row_total <> 70 then
        raise_application_error(-20293,'Expected 20 seed tables with 70 rows in this coursework instance.');
    end if;
    dbms_output.put_line('SEED TOTAL ' || row_total || ' rows across ' || table_total || ' tables');
end;
/
exit success rollback
