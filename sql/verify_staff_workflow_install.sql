declare
    ready pls_integer;
begin
    select count(*) into ready from user_objects where status = 'VALID' and (
      (object_type in ('PACKAGE','PACKAGE BODY') and object_name in ('BH_STAFF_MAINTENANCE','BH_OPERATIONS')) or
      (object_type = 'VIEW' and object_name in ('BH_APP_TOURS','BH_APP_SCHEDULE','BH_APP_FAMILY','BH_APP_AUDIT',
                                               'BH_APP_STAFF_DIRECTORY','BH_APP_DEPARTMENTS','BH_APP_ROLES','BH_APP_AGENTS')));
    if ready <> 12 then raise_application_error(-20300, 'Staff workflow migration is incomplete.'); end if;
end;
/
