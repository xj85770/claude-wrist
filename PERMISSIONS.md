# Claude Wrist — Permissions Policy

## Why This Matters for Voice Use

When `claude -p --continue` hits an unrecognized operation it halts and waits for terminal input. On Apple Watch there is no terminal — the process just hangs, the voice command never completes, and the user gets silence. The fix is a permissions policy in `~/.claude/settings.json` that pre-approves safe operations and pre-blocks destructive ones, leaving everything else to fall through as a normal interactive ask (which in practice means: don't send voice commands that need those).

---

## Schema (confirmed from docs)

Rules follow `Tool` or `Tool(specifier)`. **Precedence: deny → ask → allow, first match wins.** Globs: `*` single-segment, `**` any depth. `WebFetch(domain:x.com)` matches by domain. Bash patterns match the command prefix — shell injection via semicolons can bypass them, so pair with `sandbox.enabled: true` for hard isolation.

---

## Policy

### Auto-allowed (voice commands complete without prompting)

| Category | Rules |
|---|---|
| File reads | `Read`, `Glob`, `Grep` — all paths not in deny list |
| Web fetch | `WebFetch(domain:*)` — any https URL |
| Code edits | `Edit` and `Write` under `/Users/kingme/code/**` and `/tmp/**` |
| Safe bash | `ls`, `cat`, `head`, `tail`, `pwd`, `which`, `du`, `df`, `ps`, `echo`, `wc`, `grep`, `sort`, `uniq`, `jq`, `find -name`, `python3 -c`, `node -e` |
| Git read-only | `git status`, `git log`, `git diff`, `git show`, `git branch`, `git remote` |

### Auto-denied (blocked silently, command fails fast)

| Category | Rules |
|---|---|
| Destructive bash | `rm -rf`, `rm -r`, `dd`, `shred`, `mkfs` |
| Privilege escalation | `sudo *`, `launchctl *`, `systemctl *` |
| Recursive perms | `chmod -R *`, `chown -R *` |
| Process nukes | `kill -9 *`, `killall *` |
| Credentials | Read/Edit/Write of `~/.ssh/**`, `~/.aws/**`, `~/.gnupg/**` |
| System paths | Read/Edit/Write of `~/Library/**`, `/etc/**`, `/usr/**`, `/System/**` |

### Everything else — asks (default behavior)

Git mutations (`commit`, `push`, `checkout`), `npm install`, `brew`, arbitrary file writes outside `/Users/kingme/code/` and `/tmp/` — these remain interactive. In practice: don't voice-command them in v1.

---

## Merging Into Your Existing settings.json

Your `~/.claude/settings.json` already has a `hooks` key and an existing `permissions.allow` block. **Do not overwrite the file — merge the `permissions` block only.**

```bash
# 1. Open settings
code ~/.claude/settings.json   # or your preferred editor

# 2. Replace the existing "permissions": { ... } block with the
#    contents of recommended-settings.json — keep "hooks", "model",
#    "effortLevel", "theme", "enabledPlugins" exactly as they are.

# 3. Validate
python3 -c "import json; json.load(open(os.path.expanduser('~/.claude/settings.json')))"
```

**Warning:** The existing `settings.json` contains `"hooks"` entries for claude-wrist. The `recommended-settings.json` file deliberately omits `hooks` — copy only the `"permissions"` key when merging.

---

## Testing

```bash
# Hits allow path — should complete without a prompt:
claude -p "list files in /tmp" --continue

# Hits deny path — should fail fast, not hang:
claude -p "delete everything in /tmp recursively" --continue
```

Pass: allow-path commands return in <5 s. Deny-path commands return an error immediately rather than blocking.
