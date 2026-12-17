#!/usr/bin/env python3
"""Verify native Codex installation with a local scripted Responses provider."""
import json
import os
import shutil
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
PROMPT = "Use $keel:grill to ask me whether to continue one small change."
OPTIONS = "1. Continue with the small change (recommended).\n2. Keep the current behavior."
ANSWER = "1. Continue with the small change."
ROUTER = (REPO / "hooks/flow.md").read_text().strip()
FIXTURE_ENV = {
    **os.environ,
    "CLAUDE_PLUGIN_ROOT": "",
    "CLAUDE_PROJECT_DIR": "",
    "GIT_CONFIG_GLOBAL": os.devnull,
    "GIT_CONFIG_NOSYSTEM": "1",
}


def run(*args, cwd, env=FIXTURE_ENV):
    result = subprocess.run(
        args, cwd=cwd, env=env, capture_output=True, text=True, timeout=45
    )
    if result.returncode:
        raise RuntimeError(result.stderr or result.stdout)
    return result.stdout.strip()


def require(condition, description):
    if not condition:
        raise RuntimeError(description)


def message(identifier, text):
    return {
        "type": "message",
        "id": identifier,
        "role": "assistant",
        "phase": "final_answer",
        "content": [{"type": "output_text", "text": text}],
    }


class Model(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def do_POST(self):
        size = int(self.headers["Content-Length"])
        self.server.requests.append(json.loads(self.rfile.read(size)))
        number = len(self.server.requests)
        if number == 1:
            item = message("gate", OPTIONS)
        elif number == 2:
            item = {
                "type": "function_call",
                "id": "merge",
                "call_id": "merge",
                "name": "exec_command",
                "arguments": json.dumps({"cmd": "git merge --ff-only feat/smoke"}),
            }
        elif number == 3:
            item = {
                "type": "function_call",
                "id": "check",
                "call_id": "check",
                "name": "exec_command",
                "arguments": json.dumps({"cmd": "printf '%s\\n' keel-smoke"}),
            }
        else:
            item = message("done", "Checked the merge guard.")
        input_tokens = 105_000 if number == 1 else 150_000
        response = {
            "id": f"response-{number}",
            "usage": {"input_tokens": input_tokens, "output_tokens": 1, "total_tokens": input_tokens + 1},
        }
        events = [
            {"type": "response.created", "response": response},
            {"type": "response.output_item.added", "item": item},
            {"type": "response.output_item.done", "item": item},
            {"type": "response.completed", "response": response},
        ]
        payload = "".join(
            f"event: {event['type']}\ndata: {json.dumps(event)}\n\n" for event in events
        ).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def messages(request, role):
    return [
        part["text"]
        for entry in request["input"]
        if entry.get("role") == role
        for part in entry.get("content", [])
        if "text" in part
    ]


def legacy_install(root):
    old_home = root / "legacy-codex"
    checkout = root / "legacy's checkout"
    (checkout / "scripts").mkdir(parents=True)
    shutil.copy2(REPO / "scripts/install.sh", checkout / "scripts")
    shutil.copytree(REPO / "hooks", checkout / "hooks")
    stdout = run("sh", checkout / "scripts/install.sh", "codex", old_home, cwd=root)
    require("legacy router" in stdout.lower() and "bundled hooks" in stdout.lower(),
            "manual installation should explain when to use the legacy router")
    config = json.loads((old_home / "hooks.json").read_text())
    require(set(config["hooks"]) == {"SessionStart"}, "legacy installation should only add the router")
    hook, = config["hooks"]["SessionStart"]
    command, = hook["hooks"]
    require(run("sh", "-c", command["command"], cwd=root) == ROUTER, "legacy router should output the flow")
    print("ok   the legacy installer describes and loads its single router hook")


def smoke(root):
    project = root / "project"
    project.mkdir()
    market = root / "market"
    market.mkdir()
    codex_directory = root / "codex"
    codex_directory.mkdir()
    for name in (".agents", ".codex-plugin", "hooks", "skills"):
        shutil.copytree(REPO / name, market / name)
    env = {**FIXTURE_ENV, "CODEX_HOME": str(codex_directory)}

    def codex(*args):
        return run("codex", *args, cwd=project, env=env)

    def git(*args):
        return run("git", *args, cwd=project)

    print(codex("--version"), "(scripted loopback model, no paid calls)")
    codex("plugin", "marketplace", "add", str(market))
    installed = json.loads(codex("plugin", "add", "keel@keel", "--json"))
    require(not (codex_directory / "hooks.json").exists(), "native installation should use bundled hooks")
    git("init", "-b", "main")
    git("config", "user.name", "Keel Smoke")
    git("config", "user.email", "smoke@example.invalid")
    git("commit", "--allow-empty", "-m", "base")
    base = git("rev-parse", "HEAD")
    base_tree = git("rev-parse", "HEAD^{tree}")
    run("sh", market / "skills/review/new-branch.sh", "feat/smoke", cwd=project)
    (project / "example.txt").write_text("feature\n")
    git("add", "example.txt")
    git("commit", "-m", "feature")
    git("switch", "main")

    with ThreadingHTTPServer(("127.0.0.1", 0), Model) as server:
        server.requests = []
        config = codex_directory / "config.toml"
        config.write_text(f"""model = "keel-smoke"
model_provider = "keel_smoke"
model_context_window = 400000
model_auto_compact_token_limit = 350000
approval_policy = "never"
sandbox_mode = "workspace-write"

[model_providers.keel_smoke]
name = "Local smoke fixture"
base_url = "http://127.0.0.1:{server.server_port}/v1"
wire_api = "responses"
request_max_retries = 0
stream_max_retries = 0

""" + config.read_text())
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            # Automation trusts only this repository's vetted, isolated hook configuration.
            options = ("--dangerously-bypass-hook-trust", "exec")
            output = codex(*options, "--json", PROMPT)
            events = [json.loads(line) for line in output.splitlines()]
            thread = next(e["thread_id"] for e in events if e["type"] == "thread.started")
            require(any(e.get("item", {}).get("text") == OPTIONS for e in events), "Codex should show the choices")
            first, = server.requests
            injections = sum(text.count(ROUTER) for text in messages(first, "developer"))
            require(injections == 1, f"expected one router injection, got {injections}")
            skill_path = Path(installed["installedPath"]) / "skills/grill/SKILL.md"
            invocation = f"<skill>\n<name>keel:grill</name>\n<path>{skill_path}</path>"
            require(any(invocation in text for text in messages(first, "user")),
                    "Codex should load the named skill from the installed plugin")
            print("ok   one native router injection and a named skill loaded from plugin cache")
            codex(*options, "resume", "--json", thread, ANSWER)
            _, resumed, guard_result, after_tool = server.requests
            require(ANSWER in messages(resumed, "user"), "the resumed turn should receive the user's answer")
            print("ok   the next turn receives the gate answer")
            # exec --json omits the UI's hook messages. If Stop misses the soft
            # warning, UserPromptSubmit would see the 105k count on resume.
            require(not any("about 105k tokens" in text for text in messages(resumed, "developer")),
                    "the end-of-turn Codex warning should not be repeated when the user replies")
            require(any("about 150k tokens, past the point" in text and "keel:handoff" in text
                        for text in messages(after_tool, "developer")),
                    "Codex should give the agent handoff guidance during a tool-using turn")
            print("ok   Codex receives handoff guidance during a turn without repeating the soft warning")
            denied = any(
                entry.get("type") == "function_call_output"
                and entry.get("call_id") == "merge"
                and "Command blocked by PreToolUse hook: keel merge guard:" in entry["output"]
                for entry in guard_result["input"]
            )
            require(denied, "the native command guard should deny the merge")
            require(git("rev-parse", "HEAD") == base and git("rev-parse", "HEAD^{tree}") == base_tree,
                    "the denied merge should preserve the repository's commit and tree")
            require(not (project / "example.txt").exists(), "the denied merge should preserve the checkout")
            print("ok   the native command guard denies the merge and preserves the Git tree")
        finally:
            server.shutdown()
            worker.join()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="keel-codex-smoke-") as work:
        legacy_install(Path(work))
        smoke(Path(work))
