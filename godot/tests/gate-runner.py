#!/usr/bin/env python3
"""Run the W40 integration gate serially and write its complete evidence."""
import argparse
from collections import Counter
from contextlib import redirect_stdout
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import tempfile
import time

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1]
GODOT_DIR = SOURCE / "godot"
DEFAULT_GODOT = Path.home() / "projects/.tools/godot/godot"
CACHED_NPM = Path.home() / "projects/temple-watch"
EXPECTED_BRANCH = "w40/integrate"
EXPECTED_INVOCATIONS = 182
EMBEDDED = {
    "controls_test": "run",
    "fx_test": "run",
    "map_art_meshy_test": "map_art_test",
    "map_test": "run",
    "skills_test": "run",
}
RETRY = {"feelcam22_test", "maplayout33_test"}
SUITE_TIMEOUT = 1200
TIMEOUTS = {"maplayout33_test": 1800}
NPM_TIMEOUT = 7200
SUITE_RESULT = re.compile(r"\b(\d+) checks?,\s*(\d+) (?:failures?|FAIL)\b", re.I)
FAIL = re.compile(
    r"^(?:FAIL:|[A-Z0-9_-]+ FAIL:|not ok\b|# fail [1-9]\d*\b)"
    r"|\b[1-9]\d*\s+(?:failures?|FAIL)\b|\b(?:failures?|FAIL)\s*[=:]\s*[1-9]\d*\b"
    r'|"fail"\s*:\s*[1-9]\d*',
    re.I,
)
SCRIPT_ERROR = re.compile(r"\bSCRIPT ERROR\b", re.I)
ERROR = re.compile(r"\bSCRIPT ERROR\b|\bParse Error\b|\bERROR:", re.I)
NPM_ERROR = re.compile(r"^npm (?:ERR!|error)\b", re.I)
CLEANUP = re.compile(r"ERROR: \d+ resources still in use at exit \(run with --verbose for details\)\.")
NORMAL = re.compile(r"Normal rescue bot (\d+)/20 wins")


class Interrupted(Exception):
    """The gate was stopped by its supervisor."""


def interrupt(signum, _frame):
    raise Interrupted(f"Received {signal.Signals(signum).name}")


def log(message):
    print(f"[{datetime.now(timezone.utc).isoformat(timespec='seconds')}] {message}", flush=True)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=SOURCE, env=gate_environment(), text=True).strip()


def source_branch():
    return git("branch", "--show-current")


def revision():
    return git("rev-parse", "HEAD")


def godot_binary():
    configured = os.environ.get("GODOT")
    if configured:
        binary = shutil.which(configured)
        if binary is None:
            raise ValueError(f"GODOT is not executable: {configured}")
        return str(Path(binary).resolve())
    binary = shutil.which("godot") or shutil.which(DEFAULT_GODOT)
    if binary is None:
        raise ValueError("Godot is unavailable. Set GODOT to the executable path.")
    return str(Path(binary).resolve())


def decode_recipe(text):
    before = text.index("# Real process restarts")
    recipe = text[before:].split("printf '\\nGATE_RUNNER_COMPLETE", 1)[0]
    prelude = """run_suite() { printf '%s\\0' "$@"; printf '\\036'; }
"""
    records = subprocess.check_output(
        ["bash", "-ec", prelude + recipe], cwd=GODOT_DIR, env=gate_environment(), timeout=30,
    )
    return [tuple(part.decode() for part in line.rstrip(b"\0").split(b"\0"))
            for line in records.split(b"\x1e") if line]


def inventory():
    checked_in = decode_recipe((GODOT_DIR / "test.sh").read_text())
    cases = [tuple(case) for case in json.loads((HERE / "gate-inventory.json").read_text())]
    missing_invocations = list((Counter(checked_in) - Counter(cases)).elements())
    if missing_invocations:
        raise ValueError(f"Invocations missing from the gate inventory: {missing_invocations}.")
    names = {name for name, *_ in cases}
    missing_files = sorted(name for name in names if not (GODOT_DIR / f"tests/{name}.gd").is_file())
    unregistered = sorted(path.stem for path in (GODOT_DIR / "tests").glob("*_test.gd")
                          if path.stem not in names and path.stem not in EMBEDDED)
    if missing_files or unregistered:
        raise ValueError(f"Missing suite scripts: {missing_files}. Unregistered suite scripts: {unregistered}.")
    if len(cases) != EXPECTED_INVOCATIONS:
        raise ValueError(f"Expected {EXPECTED_INVOCATIONS} suite invocations, found {len(cases)}.")
    return cases


def stop(process):
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        pass
    # Also clean up descendants after the direct child has already exited.
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait()


def run(command, cwd, path, seconds, environment):
    started = time.monotonic()
    timed_out = False
    with path.open("w") as stream:
        process = subprocess.Popen(command, cwd=cwd, env=environment, stdout=stream,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            status = process.wait(timeout=seconds)
        except subprocess.TimeoutExpired:
            stop(process)
            status = 124
            timed_out = True
        except BaseException:
            stop(process)
            raise
    return status, timed_out, round(time.monotonic() - started, 1)


def attempt(command, cwd, path, seconds, environment, *, npm=False):
    log(f"Starting {path.stem} (timeout {seconds}s)")
    try:
        status, timed_out, elapsed = run(command, cwd, path, seconds, environment)
    except OSError as exc:
        status, timed_out, elapsed = 127, False, 0
        with path.open("a") as stream:
            print(f"ERROR: {exc}", file=stream)
    lines = [line.strip() for line in path.read_text(errors="replace").splitlines()]
    script_errors = sum(bool(SCRIPT_ERROR.search(line)) for line in lines)
    npm_errors = sum(bool(NPM_ERROR.search(line)) for line in lines) if npm else 0
    checks = sum(int(match[1]) for line in lines if (match := SUITE_RESULT.search(line)))
    notices = [line for line in lines if CLEANUP.fullmatch(line)] if status == 0 else []
    findings = [line for line in lines if line not in notices and
                (FAIL.search(line) or ERROR.search(line) or (npm and NPM_ERROR.search(line)))]
    if timed_out:
        findings.append(f"Timed out after {seconds}s.")
    elif status:
        findings.append(f"Process exited {status}.")
    if status and len(findings) == 1:
        tail = " | ".join(line for line in lines[-6:] if line)
        if tail:
            findings.append(f"Log tail: {tail}")
    normal = next((int(match[1]) for line in lines if (match := NORMAL.search(line))), None)
    result = {
        "log": str(path),
        "cwd": str(cwd),
        "command": [str(arg) for arg in command],
        "exit": status,
        "timed_out": timed_out,
        "seconds": elapsed,
        "timeout_seconds": seconds,
        "checks": checks,
        "script_errors": script_errors,
        "npm_errors": npm_errors,
        "findings": list(dict.fromkeys(findings)),
        "cleanup_notices": notices,
        "normal_rescue_wins": normal,
    }
    log(f"Finished {path.stem}: exit {status}, {len(findings)} findings, {elapsed:g}s")
    return result


def gate_environment():
    environment = dict(os.environ)
    environment.pop("XDG_DATA_HOME", None)
    return environment


def fixture_siblings(projects_dir, source_root):
    # Some suites read the original web sources or write screenshots outside res://.
    for relative in ("public", "docs/specs"):
        source = source_root / relative
        if source.is_dir():
            link = projects_dir / relative
            if not link.is_symlink():
                link.parent.mkdir(parents=True, exist_ok=True)
                link.symlink_to(source, target_is_directory=True)
    for relative in ("docs/godot", "art"):
        destination = projects_dir / relative
        source = source_root / relative
        if destination.is_dir() or not source.is_dir():
            continue
        destination.mkdir(parents=True)
        for directory in source.rglob("*"):
            if directory.is_dir():
                (destination / directory.relative_to(source)).mkdir(parents=True, exist_ok=True)


def fixture_project(work, profile, source_dir=GODOT_DIR):
    """Create a project view with its own Godot user:// storage."""
    source_dir = source_dir.resolve()
    project_dir = work.resolve() / "projects" / profile
    project_file = project_dir / "project.godot"
    if project_file.is_file():
        return project_dir
    project_dir.mkdir(parents=True)
    fixture_siblings(project_dir.parent, source_dir.parent)
    # Share the import cache so the import and the runtime suites see the same assets.
    (source_dir / ".godot").mkdir(exist_ok=True)
    for child in source_dir.iterdir():
        if child.name != "project.godot":
            (project_dir / child.name).symlink_to(child, target_is_directory=child.is_dir())
    project = (source_dir / "project.godot").read_text(encoding="utf-8")
    application = "[application]\n"
    if application not in project:
        raise ValueError("Godot project is missing its [application] section.")
    project = re.sub(r"(?m)^config/(?:use_custom_user_dir|custom_user_dir_name)=.*\n", "", project)
    settings = ("config/use_custom_user_dir=true\n"
                f"config/custom_user_dir_name={json.dumps(f'temple-watch-gate/{work.name}/{profile}')}\n")
    project_file.write_text(project.replace(application, application + settings, 1), encoding="utf-8")
    return project_dir


def suite(index, case, work, godot):
    name, *args = case
    label = f"{index:03d}-{name}"
    command = [godot, "--headless", "--path", ".", "-s", f"tests/{name}.gd", *args]
    seconds = TIMEOUTS.get(name, SUITE_TIMEOUT)
    environment = gate_environment()
    profile = "graphics-boot" if name == "graphics_boot_test" else label
    project_dir = fixture_project(work, profile)
    attempts = [attempt(command, project_dir, work / f"{label}.log", seconds, environment)]
    first = attempts[0]
    if name in RETRY and first["findings"] and not first["script_errors"]:
        retry_dir = fixture_project(work, f"{label}-rerun")
        attempts.append(attempt(command, retry_dir, work / f"{label}-rerun.log", seconds, environment))
    return {"name": name, "label": label, "arguments": args, "attempts": attempts}


def npm_gate(commit, work, timeout):
    npm_source = work / "legacy-web"
    npm_source.mkdir()
    environment = dict(gate_environment(), CI="1")
    paths = ["package.json", "package-lock.json", "biome.json", ".gitignore", "public", "tests", "tools", "functions",
             "worker.js", "wrangler.toml"]
    prepare = attempt(
        ["bash", "-o", "pipefail", "-c", 'git archive "$@" | tar -xf - -C "$NPM_SOURCE"', "_",
         commit, *paths],
        SOURCE, work / "npm-prepare.log", 120, dict(environment, NPM_SOURCE=str(npm_source)),
    )
    if prepare["findings"]:
        return {"name": "npm test", "label": "npm package preparation", "attempts": [prepare]}
    lock = npm_source / "package-lock.json"
    cached_lock = CACHED_NPM / "package-lock.json"
    dependencies = CACHED_NPM / "node_modules"
    if dependencies.is_dir() and cached_lock.is_file() and lock.read_bytes() == cached_lock.read_bytes():
        (npm_source / "node_modules").symlink_to(dependencies)
    else:
        install = attempt(["npm", "ci"], npm_source, work / "npm-ci.log", 1200, environment, npm=True)
        if install["findings"]:
            return {"name": "npm test", "label": "npm dependency installation", "attempts": [install]}
    manifest_path = npm_source / "package.json"
    manifest = json.loads(manifest_path.read_text())
    original = manifest["scripts"]["test"]
    stages = original.split(" && ")
    if any("&&" in stage or "\n" in stage for stage in stages):
        raise ValueError("Legacy npm test no longer uses a plain && stage list.")
    driver = ['#!/usr/bin/env bash', 'result=0', 'stage=0']
    for command in stages:
        driver.extend([
            'stage=$((stage + 1))',
            f"printf '\\n=== NPM STAGE %s %s ===\\n' \"$stage\" {shlex.quote(command)}",
            f"bash -c {shlex.quote(command)}",
            'status=$?',
            'if (( status != 0 )); then',
            f"  printf 'FAIL: npm stage %s exited %s (%s)\\n' \"$stage\" \"$status\" {shlex.quote(command)}",
            '  result=1',
            'fi',
        ])
    driver.append('exit "$result"')
    (npm_source / "w40-legacy-gate.sh").write_text("\n".join(driver) + "\n")
    (work / "npm-test-original.txt").write_text(original + "\n")
    # Keep every original command and npm's lifecycle environment. Only the archived
    # copy's && chain is replaced so a failed legacy stage cannot hide later results.
    manifest["scripts"]["test"] = "bash ./w40-legacy-gate.sh"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
    result = attempt(["npm", "test"], npm_source, work / "npm-test.log", timeout, environment, npm=True)
    return {"name": "npm test", "label": "npm test", "attempts": [result]}


def final_attempt(entry):
    return entry["attempts"][-1]


def write_file(path, contents):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(contents)
    temporary.replace(path)


def checkpoint(state, result_json):
    suites = state["suites"]
    passed = sum(not final_attempt(entry)["findings"] for entry in suites)
    state.update(status="running", completed=False, passed=passed, failed=len(suites) - passed)
    write_file(result_json, json.dumps(state, indent=2) + "\n")


def write_summary(state, result_path, result_json):
    suites = state["suites"]
    passed = sum(not final_attempt(entry)["findings"] for entry in suites)
    failed = len(suites) - passed
    steps = state["steps"] + suites
    for entry in steps:
        entry["status"] = "failed" if final_attempt(entry)["findings"] else "passed"
    bad_steps = [entry for entry in steps if entry["status"] == "failed"]
    recovered = [entry for entry in suites if len(entry["attempts"]) > 1 and entry["status"] == "passed"]
    script_count = sum(final_attempt(entry)["script_errors"] for entry in steps)
    complete = len(suites) == len(state["inventory"]) and len(state["steps"]) == 2
    green = complete and not bad_steps and not state["runner_issues"] and script_count == 0
    state.update(status="passed" if green else "failed", completed=complete, passed=passed, failed=failed,
                 script_errors=script_count, recovered=[entry["label"] for entry in recovered])
    write_file(result_json, json.dumps(state, indent=2) + "\n")
    suspects = [entry["label"] for entry in bad_steps]
    if state["runner_issues"]:
        suspects.append("gate runner")
    if not complete:
        suspects.append("incomplete gate")
    first = "GATE-PASSED (pending ship)" if green else "GATE-FAILED " + ", ".join(suspects)
    lines = [first, "", f"Commit {state['commit']}", "",
             f"Godot invocations: {len(suites)}/{len(state['inventory'])} completed, {passed} passed / {failed} failed.",
             f"SCRIPT ERROR lines: {script_count}.",
             f"Attempt logs: {state['work']}", ""]
    lines.extend(f"- {entry['label']}: {entry['status']} ({final_attempt(entry)['log']})"
                 for entry in state["steps"])
    lines.extend(["- PCK size: pending.", "- Live phone screenshot: pending.", ""])
    if bad_steps:
        lines.extend(["## Failures", ""])
        for entry in bad_steps:
            for result in entry["attempts"]:
                findings = "; ".join(result["findings"])
                lines.append(f"- {entry['label']}: {findings}. Log: {result['log']}")
        lines.append("")
    if state["runner_issues"]:
        lines.extend(["## Runner", "", *[f"- {issue}" for issue in state["runner_issues"]], ""])
    if recovered:
        lines.extend(["## Passed on a single rerun", ""])
        for entry in recovered:
            first_attempt, second = entry["attempts"]
            findings = "; ".join(first_attempt["findings"])
            lines.append(f"- {entry['label']}: {findings}. Initial log: {first_attempt['log']}. "
                         f"Passing log: {second['log']}")
        lines.append("")
    notices = [(entry["label"], result["log"]) for entry in steps for result in entry["attempts"]
               if result["cleanup_notices"]]
    if notices:
        lines.extend(["## Resource cleanup notices", "",
                      *[f"- {label}: {path}" for label, path in notices], ""])
    write_file(result_path, "\n".join(lines).rstrip() + "\n")
    log(first)
    return 0 if green else 1


def run_gate(result_path, timeout):
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGINT, interrupt)
    result_json = result_path.parent / "gate-result.json"
    work = Path(tempfile.mkdtemp(prefix="gate-", dir=result_path.parent))
    state = {"commit": "unknown", "work": str(work), "inventory": [], "embedded": EMBEDDED,
             "steps": [], "suites": [], "runner_issues": []}
    try:
        state["commit"] = revision()
        write_file(result_path, f"GATE-RUNNING {state['commit']}\n\n"
                   f"Progress is recorded in {result_json}. Attempt logs: {work}\n")
        if source_branch() != EXPECTED_BRANCH:
            raise ValueError(f"Run this gate from the {EXPECTED_BRANCH} branch.")
        state["inventory"] = inventory()
        checkpoint(state, result_json)
        godot = godot_binary()
        log(f"Running {len(state['inventory'])} Godot invocations serially at {state['commit']}")
        import_dir = fixture_project(work, "import")
        imported = attempt([godot, "--headless", "--path", ".", "--import"], import_dir,
                           work / "godot-import.log", SUITE_TIMEOUT, gate_environment())
        state["steps"].append({"name": "import", "label": "Godot import", "attempts": [imported]})
        checkpoint(state, result_json)
        if imported["findings"]:
            state["runner_issues"].append("Godot import failed before the suite invocations.")
        else:
            for index, case in enumerate(state["inventory"], 1):
                state["suites"].append(suite(index, case, work, godot))
                checkpoint(state, result_json)
        state["steps"].append(npm_gate(state["commit"], work, timeout))
        if revision() != state["commit"] or source_branch() != EXPECTED_BRANCH:
            state["runner_issues"].append("Source HEAD or branch changed during the gate.")
    except Exception as exc:
        state["runner_issues"].append(f"{type(exc).__name__}: {exc}")
    return write_summary(state, result_path, result_json)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", action="store_true", help="Check and print the invocation list.")
    parser.add_argument("--result", type=Path, help="Path to the Markdown result.")
    parser.add_argument("--log", type=Path, help="Path to the execution log.")
    parser.add_argument("--timeout", type=int, default=NPM_TIMEOUT,
                        help="Timeout in seconds for the complete npm test step (default: %(default)s).")
    options = parser.parse_args()
    if options.inventory:
        cases = inventory()
        print(json.dumps({"invocations": len(cases), "embedded": EMBEDDED, "inventory": cases}, indent=2))
        return 0
    if options.result is None or options.log is None:
        parser.error("--result and --log are required")
    if options.timeout <= 0:
        parser.error("--timeout must be positive")
    result_path = options.result.resolve()
    log_path = options.log.resolve()
    result_json = result_path.parent / "gate-result.json"
    if result_path == result_json:
        parser.error("--result must differ from the checkpoint path")
    if log_path in (result_path, result_json):
        parser.error("--log must differ from the result and checkpoint paths")
    result_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with log_path.open("w", encoding="utf-8") as stream, redirect_stdout(stream):
        return run_gate(result_path, options.timeout)


if __name__ == "__main__":
    raise SystemExit(main())
