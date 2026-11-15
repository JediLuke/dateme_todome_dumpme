"""Hold the TEST memex's sqlite write lock for N seconds, as another program would.

usage: python3 -I qa/patches/busy_lock.py N &   (prints "locked", then "released")
Only ever /tmp/todome_test_memex (QA B-435, B-436).
"""
import sqlite3, sys, time
c = sqlite3.connect("/tmp/todome_test_memex/wiki.db", isolation_level=None, timeout=5)
c.execute("BEGIN EXCLUSIVE")
print("locked", flush=True)
time.sleep(float(sys.argv[1]))
c.execute("ROLLBACK")
print("released", flush=True)
