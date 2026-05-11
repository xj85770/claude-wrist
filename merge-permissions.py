#!/usr/bin/env python3
"""
merge-permissions.py — safely merge recommended-settings.json permissions into ~/.claude/settings.json.

Usage:
  python3 merge-permissions.py              # interactive merge
  python3 merge-permissions.py --dry-run    # show diff, no writes
  python3 merge-permissions.py --restore <backup-path>  # restore a backup
"""

import argparse
import json
import os
import sys
import time
from pathlib import Path

RECOMMENDED = Path("/Users/kingme/code/claude-wrist/recommended-settings.json")
TARGET = Path("~/.claude/settings.json").expanduser()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

def load_json(path: Path) -> dict:
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        print(f"ERROR: File not found: {path}", file=sys.stderr)
        sys.exit(1)
    except json.JSONDecodeError as e:
        print(f"ERROR: Invalid JSON in {path}: {e}", file=sys.stderr)
        sys.exit(1)


def dump_json(d: dict, path: Path) -> None:
    with open(path, "w") as f:
        json.dump(d, f, indent=2)
        f.write("\n")


def backup_path() -> Path:
    ts = int(time.time())
    return TARGET.with_suffix(f".json.bak-claude-wrist-{ts}")


def count_rules(perms: dict) -> tuple[int, int, int]:
    allow = len(perms.get("allow", []))
    deny  = len(perms.get("deny", []))
    ask   = len(perms.get("ask", []))
    return allow, deny, ask


def permissions_diff(old_perms: dict | None, new_perms: dict) -> str:
    """Return a human-readable diff of what would change."""
    lines = []

    def fmt_list(label, old_items, new_items):
        old_set = set(old_items or [])
        new_set = set(new_items or [])
        added   = sorted(new_set - old_set)
        removed = sorted(old_set - new_set)
        kept    = sorted(old_set & new_set)
        if added:
            for item in added:
                lines.append(f"  + [{label}] {item}")
        if removed:
            for item in removed:
                lines.append(f"  - [{label}] {item}")
        if kept and not added and not removed:
            lines.append(f"  = [{label}] {len(kept)} rules unchanged")

    if old_perms is None:
        lines.append("  (no existing permissions block — will add fresh)")
        allow, deny, ask = count_rules(new_perms)
        lines.append(f"  + {allow} allow rules, {deny} deny rules, {ask} ask rules")
    else:
        for category in ("allow", "deny", "ask"):
            old_items = old_perms.get(category, [])
            new_items = new_perms.get(category, [])
            fmt_list(category, old_items, new_items)
        if not lines:
            lines.append("  (permissions block identical — no changes)")

    return "\n".join(lines)


# ---------------------------------------------------------------------------
# subcommands
# ---------------------------------------------------------------------------

def cmd_restore(backup: str) -> None:
    src = Path(backup).expanduser()
    if not src.exists():
        print(f"ERROR: Backup file not found: {src}", file=sys.stderr)
        sys.exit(1)
    # validate JSON before restoring
    load_json(src)
    import shutil
    shutil.copy2(src, TARGET)
    print(f"Restored: {src} → {TARGET}")


def cmd_merge(dry_run: bool) -> None:
    # 1. load recommended
    recommended = load_json(RECOMMENDED)
    new_perms = recommended.get("permissions")
    if new_perms is None:
        print("ERROR: recommended-settings.json has no 'permissions' key.", file=sys.stderr)
        sys.exit(1)

    # 2. load existing (may not exist)
    existing: dict = {}
    if TARGET.exists():
        existing = load_json(TARGET)
    old_perms = existing.get("permissions")  # may be None

    # 3. prompt if existing permissions present
    if old_perms is not None and not dry_run:
        print("Existing permissions block found. Overwrite? [y/N]: ", end="", flush=True)
        answer = input().strip()
        if answer.lower() != "y":
            print("Aborted — settings.json not modified.")
            sys.exit(0)

    # 4. diff for --dry-run / summary
    diff_text = permissions_diff(old_perms, new_perms)

    if dry_run:
        print("=== DRY RUN — no files will be written ===\n")
        print(f"Source : {RECOMMENDED}")
        print(f"Target : {TARGET}")
        print()
        print("Permissions diff (what would change):")
        print(diff_text)
        allow, deny, ask = count_rules(new_perms)
        print(f"\nWould merge: {allow} allow rules, {deny} deny rules, {ask} ask rules")
        bak = backup_path()
        print(f"Would backup to: {bak}")
        print("\n=== DRY RUN complete — nothing written ===")
        sys.exit(0)

    # 5. backup
    bak = backup_path()
    if TARGET.exists():
        import shutil
        shutil.copy2(TARGET, bak)
    else:
        # write a marker so --restore can detect "there was nothing"
        with open(bak, "w") as f:
            json.dump({}, f, indent=2)
            f.write("\n")

    # 6. merge
    merged = dict(existing)
    merged["permissions"] = new_perms
    dump_json(merged, TARGET)

    # 7. summary
    allow, deny, ask = count_rules(new_perms)
    print(f"Merged {allow} allow rules, {deny} deny rules, {ask} ask rules. Backup at: {bak}")


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------

def main() -> None:
    parser = argparse.ArgumentParser(
        description="Merge recommended-settings.json permissions into ~/.claude/settings.json"
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what would change without writing anything",
    )
    parser.add_argument(
        "--restore",
        metavar="BACKUP_PATH",
        help="Restore settings.json from a backup file",
    )
    args = parser.parse_args()

    if args.restore:
        cmd_restore(args.restore)
    else:
        cmd_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    main()
