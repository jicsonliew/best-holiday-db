"""Observe real Oracle row-lock blocking in two rollback-only Phase 2 scenarios."""

import argparse
import getpass
import os
from pathlib import Path
import re
import select
import subprocess
import time


def start(command, password):
    process = subprocess.Popen(
        command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0,
    )
    process.stdin.write(password)
    return process


def wait_for(process, marker, timeout=20):
    collected = bytearray()
    deadline = time.monotonic() + timeout
    while marker not in collected:
        wait = max(0, deadline - time.monotonic())
        if not select.select([process.stdout], [], [], wait)[0]:
            raise RuntimeError(f"SQL*Plus did not reach {marker.decode()}.")
        chunk = os.read(process.stdout.fileno(), 4096)
        if not chunk:
            raise RuntimeError(f"SQL*Plus closed before {marker.decode()}.")
        collected.extend(chunk)
    return bytes(collected)


def is_waiting(admin_command, case):
    observer_sql = f"""
        whenever sqlerror exit failure
        set heading off feedback off pagesize 0
        select count(*)
          from v$session w join v$session h on h.sid = w.blocking_session
         where w.username = 'BEST_HOLIDAY' and h.username = 'BEST_HOLIDAY'
           and w.module = 'BH_PHASE2_LOCK_TEST' and h.module = 'BH_PHASE2_LOCK_TEST'
           and w.action = '{case}-WAITER' and h.action = '{case}-HOLDER'
           and w.event = 'enq: TX - row lock contention';
        exit
    """
    result = subprocess.run(admin_command, input=observer_sql.encode(), stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=10, check=True)
    return result.stdout.strip() == b"1"


def report(raw, password):
    print(raw.replace(password.strip(), b"[REDACTED]").decode(errors="replace").strip(), flush=True)


def check_process(process, raw, outcome, password):
    report(raw, password)
    if process.returncode != 0 or outcome not in raw or re.search(rb"\b(SP2-|ORA-)", raw):
        raise RuntimeError("A concurrent SQL*Plus test failed.")


def run_case(client_command, admin_command, remote_sql, case, password):
    holder = waiter = None
    try:
        holder = start(client_command + [f"@{remote_sql}/verify_phase2_hold.sql", case], password)
        holder_output = wait_for(holder, b"HOLDER READY")
        waiter = start(client_command + [f"@{remote_sql}/verify_phase2_wait.sql", case], password)
        waiter_output = wait_for(waiter, b"WAITER STARTED")
        deadline = time.monotonic() + 20
        while not is_waiting(admin_command, case):
            if waiter.poll() is not None or time.monotonic() >= deadline:
                raise RuntimeError(f"Oracle did not report row-lock contention for {case}.")
            time.sleep(0.2)

        print(f"Observed Oracle enq: TX - row lock contention for {case}.", flush=True)
        holder.stdin.write(b"1\n")
        holder_tail, _ = holder.communicate(timeout=20)
        check_process(holder, holder_output + holder_tail, b"HOLDER ROLLED BACK", password)
        waiter_tail, _ = waiter.communicate(timeout=20)
        check_process(waiter, waiter_output + waiter_tail, b"WAITER ROLLED BACK", password)
        print(f"PASS {case}: holder and waiter both rolled back.", flush=True)
    finally:
        for process in (waiter, holder):
            if process and process.poll() is None:
                process.kill()
                process.communicate(timeout=10)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--podman", default="podman")
    parser.add_argument("--container", default="best-holiday-oracle")
    parser.add_argument("--remote-sql", default="/tmp/best-holiday-workspace-sql")
    parser.add_argument("--password-file", type=Path, help="Owner-only file containing the schema password")
    args = parser.parse_args()
    password = (args.password_file.read_bytes() if args.password_file else
                getpass.getpass("BEST_HOLIDAY password: ").encode()).strip() + b"\n"
    if password == b"\n":
        raise ValueError("Enter the existing BEST_HOLIDAY password.")
    client = [args.podman, "exec", "-i", args.container, "sqlplus", "-s", "-L"]
    admin = client + ["/ as sysdba"]
    owner = client + ["best_holiday@//localhost:1521/FREEPDB1"]
    for case in ("CAPACITY", "PAYMENT"):
        run_case(owner, admin, args.remote_sql, case, password)


if __name__ == "__main__":
    main()
