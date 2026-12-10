prompt V003 Protect issued invoice totals and append-only audit rows

create or replace trigger trg_invoice_freeze_total
before update of invoice_total on invoice
for each row
begin
    if :new.invoice_total is null or :new.invoice_total <> :old.invoice_total then
        raise_application_error(-20010, 'The issued invoice total is fixed.');
    end if;
end;
/

create or replace trigger trg_audit_append_only
before insert or update or delete on audit_log
for each row
begin
    if updating or deleting then
        raise_application_error(-20011, 'Audit records are append-only.');
    end if;

    -- Oracle does not support a CHECK constraint on these CLOB columns.
    if (:new.action_type = 'INSERT' and :new.old_value is not null)
       or (:new.action_type = 'DELETE' and :new.new_value is not null) then
        raise_application_error(-20012, 'An audit event cannot have a value on the absent side.');
    end if;
end;
/
