-- Shared preflight used by the top-level owner scripts.
begin
    if sys_context('USERENV', 'SESSION_USER') <> 'BEST_HOLIDAY'
       or sys_context('USERENV', 'CURRENT_SCHEMA') <> 'BEST_HOLIDAY'
       or sys_context('USERENV', 'CON_NAME') <> 'FREEPDB1' then
        raise_application_error(-20004, 'Connect as BEST_HOLIDAY to FREEPDB1.');
    end if;
end;
/
