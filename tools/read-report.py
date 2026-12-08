"""Print a report the plugin saved via PersistentDB.

Usage: python tools/read-report.py [key]   (default key: ui_report)
Reads the Beta client's plugin database read-only. The client may only write the database when the
plugin is disabled or the client closes.
"""
import sqlite3
import sys

PLUGIN = "Noticeboard"
DB = "C:/ProgramData/Jagex/RuneScape-BETA/plugins/PluginData.db"
key = sys.argv[1] if len(sys.argv) > 1 else "ui_report"

conn = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
rows = conn.execute(
    "SELECT PluginID, Type, Value FROM DataStore WHERE Key = ? AND PluginID = ?", (key, PLUGIN)
).fetchall()
if not rows:
    print(f"No '{key}' entry yet. Disable the plugin or close the client: it may only write the DB then.")
    sys.exit(1)
for plugin_id, value_type, value in rows:
    text = value.decode("utf-8", "replace") if isinstance(value, bytes) else str(value)
    print(f"--- plugin={plugin_id} type={value_type}")
    print(text)
