#!/usr/bin/env python3
"""Tag each agent pane with the account it runs under, for the Herdr sidebar.

The agent name is reported as the value of one of three pane tokens:
  $jacey (company account, mint) / $nelya (personal account, orange) / $acct (anything else)
so the sidebar row can color "claude" / "codex" by account. Runs on the Herdr server machine.
Account = email of the agent's login: claude -> <CLAUDE_CONFIG_DIR or ~/.claude>/.claude.json
(~/.claude.json for the default dir), codex -> <CODEX_HOME or ~/.codex>/auth.json id_token,
agy -> ~/.gemini/antigravity-cli/antigravity-oauth-token id_token_email, or the latest
"authenticated successfully as" line in its cli.log (macOS keeps the login in the keychain).
Email -> token name comes from ~/.config/herdr/agent-accounts.json on each machine (kept out of
this public repo), e.g. {"me@example.com": "nelya", "me@company.com": "jacey"}.
"""
import base64, json, os, platform, re, subprocess, sys

H = os.environ.get("HERDR_BIN_PATH") or "herdr"
HOME = os.path.expanduser("~")
TOKENS = ("jacey", "nelya", "acct")


def herdr(*args):
    out = subprocess.run([H, *args], capture_output=True, text=True, timeout=10).stdout
    return json.loads(out) if out.strip() else {}


def env_of(pid):
    try:
        if platform.system() == "Linux":
            with open(f"/proc/{pid}/environ", "rb") as f:
                pairs = f.read().split(b"\0")
            return dict(p.decode(errors="replace").split("=", 1) for p in pairs if b"=" in p)
        out = subprocess.run(["ps", "-E", "-ww", "-o", "command=", "-p", str(pid)],
                             capture_output=True, text=True, timeout=5).stdout
        return dict(w.split("=", 1) for w in out.split() if "=" in w and w.split("=", 1)[0].isupper())
    except Exception:
        return {}


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def accounts():
    return load(os.path.join(HOME, ".config", "herdr", "agent-accounts.json"))


def agy_email(env):
    base = os.path.join(HOME, ".gemini", "antigravity-cli")
    email = load(os.path.join(base, "antigravity-oauth-token")).get("id_token_email")
    if email:
        return email
    # macOS keeps the agy login in the keychain (no token file); the CLI log records
    # "OAuth: authenticated successfully as <email>" — take the latest one.
    try:
        with open(os.path.join(base, "cli.log"), encoding="utf-8", errors="replace") as f:
            hits = re.findall(r"authenticated successfully as (\S+@\S+)", f.read())
        return hits[-1] if hits else None
    except Exception:
        return None


def claude_email(env):
    d = env.get("CLAUDE_CONFIG_DIR")
    path = os.path.join(d, ".claude.json") if d else os.path.join(HOME, ".claude.json")
    return (load(path).get("oauthAccount") or {}).get("emailAddress")


def codex_email(env):
    tok = (load(os.path.join(env.get("CODEX_HOME") or os.path.join(HOME, ".codex"), "auth.json"))
           .get("tokens") or {}).get("id_token", "")
    try:
        p = tok.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4))).get("email")
    except Exception:
        return None


def account(pane_id, agent):
    procs = (herdr("pane", "process-info", "--pane", pane_id).get("result", {})
             .get("process_info", {}).get("foreground_processes") or [])
    proc = next((p for p in procs if agent in (p.get("cmdline") or "")), procs[-1] if procs else None)
    if not proc:
        return "acct"
    env = env_of(proc["pid"])
    email = {"claude": claude_email, "codex": codex_email, "agy": agy_email}.get(agent, lambda e: None)(env)
    return accounts().get(email, "acct")


def main():
    for pane in herdr("pane", "list").get("result", {}).get("panes", []):
        pid, agent = pane["pane_id"], pane.get("agent")
        args = ["pane", "report-metadata", pid, "--source", "account"]
        if agent:
            who = account(pid, agent)
            args += ["--token", f"{who}={agent}"] + [a for t in TOKENS if t != who for a in ("--clear-token", t)]
        else:
            args += [a for t in TOKENS for a in ("--clear-token", t)]
        subprocess.run([H, *args], capture_output=True, timeout=10)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(f"agent_account: {e}", file=sys.stderr)
