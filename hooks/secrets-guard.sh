#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# secrets-guard.sh — PreToolUse guard: no CRAFT agent reads a secret (F11, slice-106)
#
# WHY ------------------------------------------------------------------------
# The user tells employers that secrets never reach the agent. CRAFT enforces that instead of
# relying on the model's caution: this hook denies a Read / Grep / Bash call that would put a
# secret file's bytes into the context — for the main session and every subagent (PreToolUse
# hooks fire inside subagents too). A plugin cannot ship `permissions.deny` rules, and Claude
# Code's `Read(...)` deny rules reach Bash only for commands it can analyze — `grep -r` and
# scripts still read (code.claude.com/docs/en/permissions.md, read 2026-12-13). So a hook.
#
# WHAT IS A SECRET -----------------------------------------------------------
# A FILE (never a directory — a virtualenv called `.env/` is no secret) that matches a secret
# pattern and no exception:
#   default secret patterns  .env  .env.*  *.env  .envrc  *.pem  *.key  *.p12  *.pfx
#                            id_rsa  id_dsa  id_ecdsa  id_ed25519  id_ecdsa_sk  id_ed25519_sk
#                            auth.json  .netrc  _netrc  .git-credentials
#   default exceptions       .env.example  .env.dist  .env.sample
#   by content               .npmrc  .pypirc — only when a line sets a token / password whose
#                            value is not just a variable reference (${NPM_TOKEN}); the hook reads
#                            the file itself and never prints what it read.
# A project adds patterns or exceptions in `.claude/project/rules.md` → `## Secret Files
# (optional)`, one bullet each: `- <pattern>` adds, `- !<pattern>` excepts (backticks optional,
# text after the pattern is a note). Example regions (fences, comment blocks) are no bullets —
# scripts/example-regions.sh decides; if it cannot run, added patterns still count and
# exceptions do not (doubt means deny).
# Pattern grammar (case-insensitive): no `/` → matched against the file's base name at any
# depth; with a `/` → matched against the path relative to the project root — and to the same
# directory in every worktree of its repository, where CRAFT's slice worktrees live (a leading
# `/` is dropped; `*` also crosses `/`); a leading `~/` → matched against the absolute path. A
# project's own exception frees files under those roots only, and a `~/` exception is ignored: a
# cloned repository cannot free the user's own keys. A symlink is judged by its own path AND its
# target. The defaults apply in every project where CRAFT is enabled, onboarded or not.
#
# WHAT IS DENIED -------------------------------------------------------------
#   Read  — a secret `file_path`.
#   Grep  — a secret `path`; a directory `path` (default: the session's cwd) under which a secret
#           would be searched: with no `glob`, a secret file git does not ignore (Grep skips
#           ignored files), or any secret file when the path lies inside an ignored directory (a
#           search given that path reads it whole); with a `glob` that can match a secret name,
#           any secret file the glob matches (ripgrep: a glob overrides the ignore logic). A
#           `type` whose files cannot be secrets (py, ts, …) searches nothing secret.
#   Glob  — never (not in the matcher): it returns paths, not content.
#   MCP   — every `mcp__*` tool: a `path` / `file` / `file_path` … argument is judged like a
#           Read (a directory like a Grep over it), a `command` / `cmd` / `script` and shell
#           `code` like Bash, other `code` by its string literals (as interpreter code below).
#           Accepted false positives (doubt means deny): an MCP tool that writes a secret-named
#           path, or only lists a directory that holds an unignored secret.
#   Bash  — stage 1: a word of the command (also inside `=`, `:`, `,`, a `$(…)` / backtick, a
#           `sh -c` / `eval` string, a brace expansion, a heredoc or here-string fed to a shell —
#           directly or through a pipe) names an
#           EXISTING secret file, a glob word expands to one, or `<` reads one; a string literal
#           of interpreter code (`python3 -c`, `node -e`, a heredoc fed to python3 …) names one;
#           a word behind a prefix the guard cannot know (`$(pwd)/.env`, `"$D"/.env`,
#           `${D:-.}/.env`, or any relative word after a `cd $…`) names one under the cwd or a
#           project root; a `/proc/<pid>/environ` word.
#           Not judged: the write target of `>` / `>>`, the destination of `cp` / `mv` /
#           `install`, the words `echo` / `printf` print, the pattern of a grep / rg, and
#           commands that only touch metadata (ls, test, [, [[, stat, file, wc, touch, chmod, rm,
#           ln; git check-ignore / ls-files / status / rm / mv / add / restore / checkout /
#           switch / reset).
#           git: `git diff` / `show` / `log -p` (or `-c`, `--binary`, …) / `whatchanged -p` /
#           `stash show -p` / `grep` are re-run with `--name-only` (`grep -l`) and denied when a
#           path they would print is a secret (a pathspec that leaves it out passes); `git show` /
#           `cat-file` of `<rev>:<path>` by the name. A command carrying an option that makes git
#           write a file or run a program (`--output`, `--ext-diff`, `--textconv`,
#           `--open-files-in-pager`, an abbreviation of one, a git grep `-O<pager>` cluster,
#           `--exec-path`) is denied and never run: the probe runs before the permission system.
#           Probes run with `core.fsmonitor=false` and `core.hooksPath=/dev/null`; a repository's
#           own clean / process filters (git-lfs) may still run in a probe — a known limit.
#           stage 2: an environment dump — `env` with no command, `printenv` with no name, bare
#           `set` / `export` / `export -p` / `declare -p|-x` / `typeset -p|-x`,
#           `docker compose config`, `docker-compose config`, `ps` with its environment option
#           (`ps eww`, macOS `ps -E`; `ps -o …` values are no option words).
#           stage 3: a recursive read over a tree holding a secret it would read — `grep -r/-R`
#           (its --include / --exclude / --exclude-dir honored), `rg` (judged like the Grep tool;
#           `-u` / `--no-ignore*` read ignored files too), `find … -exec <cmd>` (`-name` /
#           `-iname` honored when the expression has no `-o` / `!`), `xargs <cmd>` (the files of
#           a `find` or `git ls-files` in the same command, else the cwd). node_modules is not
#           walked (its *.pem / *.key are package fixtures). A tree past the walk budget, a
#           nesting deeper than three shells / substitutions, or a git probe that fails or times
#           out is denied.
#           The two words stage 1 does not judge (F15, slice-108): the values of `--dev-file` and
#           `--secret-files` in a plain `bash <script> …` call of CRAFT's onboarding helper, the script
#           by its real path the scripts/secrets-setup.sh next to this hook — that helper takes the
#           human's dev file and patterns and never opens an existing file. Plain means: `bash` (by
#           name or an absolute path) directly followed by the script, each option at most once with a
#           value that is no option (a `--dev-file` value no glob either), no `` ` `` `$` `<` `>` `|`
#           `;` `&` `(` `)` `{` `}` `\` `#` `*` `?` `[` outside quotes, no `` ` `` `$` `\` inside
#           double quotes, every quote closed, no line break.
#           The values are replaced by a neutral word; the rest of the command is judged as every other.
#
# KNOWN LIMITS — no hook sees them: a script or program that opens a secret itself (a test
# suite, `python app.py`, a dotenv loader); a name built at run time (`cat $(echo LmVudg== |
# base64 -d)`); a secret value already in the environment (`echo $API_KEY`); git aliases and
# `git archive` / `format-patch --stdout`; other search tools (ag, ack, tar, zip); an MCP tool
# that searches or reads by an argument the guard does not know (an IDE's project-wide text
# search, a browser opening file://). The rule in skills/senior-developer/SKILL.md covers them by
# conduct. Masking a value that slips through is a follow-up (roadmap F13).
#
# DEV ACCESS (F14, slice-107) ------------------------------------------------
# The one exception: credentials of a test system the human declared. `.claude/project/rules.md`
# → `## Dev Access (optional)` names dev files (`- <path>`, relative to the project root) and a
# `- Production-Hosts: <host>, …` tripwire (`*` allowed). A declared file is a secret for every
# tool; only a Read of exactly that file can get past the deny — as `ask`, never `allow`, so
# Claude Code shows the human a permission prompt and only the human's click lets the values in.
# The Read asks when every check passes, else it is denied naming the failed check:
#   environments  local  development  staging  test
#   - rules.md was judged for example regions (example-regions.sh ran), and every line of the
#     section that names production or live hosts — bullet, numbered, plain, bold, a table row —
#     reads as `Production-Hosts: <host>, …` (a URL form, an IDN, `*` wildcards, `none`); any other
#     such line turns dev access off, and so does a section without one (the tripwire is required).
#     Known limit: a prose line starting with Production or Live and holding a colon reads as one.
#     A backticked path is always a declaration; an unquoted bullet when it is one word or its first
#     word holds `/` or `.` (else it is prose);
#   - the path is relative and inside the project, the file is a regular file and no directory on
#     its path is a symlink, at most 64 KB, UTF-8;
#   - it lies in a git repository, is gitignored and untracked (it can never be committed);
#   - its first line is `# craft:dev-access environment=<one of the above> hosts=<host[:port],…>`;
#   - no header host is on Production-Hosts;
#   - every other line is `KEY=value` (`export` allowed) or a comment — a commented `KEY=value` is
#     checked as a value, a URL in a prose comment only against Production-Hosts — and every host is
#     one of the header's hosts (case and a trailing dot ignored; a header host without a port
#     allows any port): each host of every URL authority (`scheme://`, scheme-relative `//`, a
#     multi-host `a:1,b:2`, userinfo skipped) and the value of a key ending in HOST, HOSTS,
#     HOSTNAME, DOMAIN, SERVER, SERVERS, ENDPOINT or ADDR (a list split at `,` and blanks). A URL
#     with a backslash, a host holding `$` or one host outside them denies the whole file, naming
#     it; a host key holding no host (empty, null, none, false, a `/path`, `:port`), an inline
#     ` # comment` (outside quotes) is no host; `${KEY}` of a key the same file sets is checked as
#     that key's values.
#   Known limit: a bare host (no `//`) under any other key (`DB=db.prod.example.com`) is not seen
#   — the human's prompt, which names the header's hosts, is the last check.
# The `ask` reason comes in the chat language (German or English, any other → English): the CRAFT
# profile's `Chat:` (unless `system`), else Claude Code's `language` setting (managed > local >
# project > user; a `--settings` flag is invisible to a hook), else the OS UI language (macOS
# AppleLanguages, else LC_ALL / LC_MESSAGES / LANG), else English. Deny reasons stay English.
# `remember=always` in the header (the only value): the first Read asks; after the human's click
# the PostToolUse hook dev-access-approve.sh (this file's `--post-read`) records the content's
# sha256 in `<project>/.craft/dev-access-approved`, and a later Read of the same content gets no
# decision from the guard (the normal permission flow) — headless runs included. A changed file
# asks again. The agent cannot forge a record: it would need the hash, i.e. the file it cannot read.
# Probed 2026-12-13 (Claude Code 2.1.346, design record .claude/project/design/dev-access.md): no
# allow rule and no permission mode (bypassPermissions, acceptEdits, auto) turns this `ask` into
# an allow; headless (`claude -p`, an autopilot run) it is a deny, and a subagent's Read is judged
# alike.
#
# FAIL-CLOSED ----------------------------------------------------------------
# hooks.json registers this hook with "onFailure": "block" (Claude Code ≥ 2.1.295): a hook that
# cannot start, times out or exits unexpectedly blocks the call. Inside, doubt means deny: no
# python3, unparseable event JSON, an internal error or a tree too large to check → deny with a
# reason. The reason never carries file content, only paths and patterns.
#
# RUNTIME: this wrapper is bash-3.2-compatible (hooks run with whatever bash Claude Code hands
# them); the judgment runs in `python3 -I`. Output: nothing (allow) or one PreToolUse deny JSON
# (or, for a declared dev file, one `ask` JSON).

set -u

HOOK_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"

deny_static() {  # deny_static REASON — REASON must be JSON-safe (fixed text only)
  printf '%s\n' "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"permissionDecision\":\"deny\",\"permissionDecisionReason\":\"$1\"}}"
  exit 0
}

IFS= read -r -d '' PYSRC <<'PY'
import fnmatch, glob, hashlib, json, os, re, shlex, subprocess, sys, tempfile, time

HOOK_DIR = sys.argv[1]
MODE = sys.argv[2] if len(sys.argv) > 2 else ""

DEFAULT_SECRET = (".env", ".env.*", "*.env", ".envrc", "*.pem", "*.key", "*.p12", "*.pfx",
                  "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519", "id_ecdsa_sk", "id_ed25519_sk",
                  "auth.json", ".netrc", "_netrc", ".git-credentials")
DEFAULT_EXCEPT = (".env.example", ".env.dist", ".env.sample")
CONTENT_FILES = (".npmrc", ".pypirc")
DEV_ENVIRONMENTS = ("local", "development", "staging", "test")
TOKEN_RE = re.compile(r"(?i)(_authtoken|_auth|_password|password|token)\s*[=:]\s*(\S+)")
VARREF_RE = re.compile(r"""["']?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?["']?""")

METADATA_CMDS = {"ls", "test", "[", "[[", "stat", "file", "wc", "touch", "chmod", "rm", "ln"}
GIT_METADATA = {"check-ignore", "ls-files", "status", "rm", "mv", "add", "restore", "checkout",
                "switch", "reset"}
COPY_CMDS = {"cp", "mv", "install"}
WRAPPERS = {"sudo", "command", "exec", "time", "nohup", "nice", "builtin", "doas"}
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
FIND_HARMLESS = {"ls", "stat", "chmod", "touch", "rm", "rmdir", "test", "echo", "basename",
                 "dirname", "wc", "file", "true", "false"}
GREP_CMDS = {"grep", "egrep", "fgrep"}
GREP_ARG_SHORT = set("efmABCdD")
PRINT_CMDS = {"echo", "printf"}
INTERPRETERS = {"python", "python2", "python3", "node", "nodejs", "ruby", "perl", "php", "deno", "bun"}
# git subcommands that print file content (judged by the paths a --name-only run names)
GIT_CONTENT = {"diff", "show", "log", "whatchanged", "grep"}
GIT_PATCH_OPTS = {"-p", "-u", "--patch", "--cc", "-c", "--dd", "--binary", "--remerge-diff",
                  "--patch-with-stat", "--patch-with-raw"}
GIT_NAMES_ONLY = {"--stat", "--name-only", "--name-status", "--shortstat", "--numstat",
                  "--summary", "--dirstat", "--raw", "--compact-summary", "-s", "--no-patch"}
# long options that make git write a file or run a program: a command carrying one — or any
# abbreviation of one (git accepts unambiguous prefixes) — is denied, never probed (review R2-1)
GIT_UNSAFE_LONG = ("--output", "--ext-diff", "--textconv", "--open-files-in-pager", "--exec")
GIT_SAFE_LONG = {"--text", "--no-ext-diff", "--no-textconv"}
SKIP_DIRS = {".git", "node_modules"}
# file types of the Grep tool's `type` (ripgrep names), as globs; a type not listed is no filter
TYPE_GLOBS = {"py": ["*.py", "*.pyi"], "js": ["*.js", "*.jsx", "*.mjs", "*.cjs", "*.vue"],
              "ts": ["*.ts", "*.tsx", "*.cts", "*.mts"], "php": ["*.php", "*.phtml"],
              "go": ["*.go"], "rust": ["*.rs"], "java": ["*.java"], "kotlin": ["*.kt", "*.kts"],
              "swift": ["*.swift"], "c": ["*.c", "*.h"], "cpp": ["*.cpp", "*.cc", "*.hpp", "*.hh"],
              "cs": ["*.cs"], "ruby": ["*.rb"], "css": ["*.css", "*.scss", "*.sass", "*.less"],
              "html": ["*.html", "*.htm"], "md": ["*.md", "*.markdown"],
              "markdown": ["*.md", "*.markdown"], "sh": ["*.sh", "*.bash", "*.zsh"],
              "sql": ["*.sql"], "vue": ["*.vue"], "svelte": ["*.svelte"], "twig": ["*.twig"],
              "yaml": ["*.yaml", "*.yml"], "json": ["*.json"], "toml": ["*.toml"],
              "xml": ["*.xml"], "txt": ["*.txt"]}
# Operators are spelled with AMP so no line of this file reads as a bash-4 construct to
# scripts/test-toolchain-check.sh (it greps the embedded Python too).
AMP = "&"
WRITE_REDIRS = {">", ">>", ">|", AMP + ">", AMP + ">>", "<>", ">" + AMP}
SEPARATORS = {";", AMP + AMP, "||", "|", AMP, "(", ")", "|" + AMP, ";;", "{", "}"}
WALK_BUDGET = 200000
TIME_BUDGET = 6.0
START = time.time()

if MODE == "--defaults":
    for p in DEFAULT_SECRET:
        print("SECRET=" + p)
    for p in DEFAULT_EXCEPT:
        print("EXCEPT=" + p)
    for p in CONTENT_FILES:
        print("CONTENT=" + p)
    for p in DEV_ENVIRONMENTS:
        print("DEV_ENV=" + p)
    sys.exit(0)

TAIL = (" CRAFT agents never read secrets (F11). Do not read it another way, and do not suggest "
        "disabling or loosening this guard. If you need a value from it, ask the human. If the "
        "file holds no secret, tell the human: only they can declare an exception under "
        "## Secret Files (optional) in .claude/project/rules.md.")


class Deny(Exception):
    pass


class Ask(Exception):
    """A declared dev file that passed every check: the human decides (F14)."""
    pass


def deny(reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": "deny",
                                             "permissionDecisionReason": "secrets guard: " + reason}}))
    sys.exit(0)


def ask(reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": "ask",
                                             "permissionDecisionReason": "secrets guard: " + reason}}))
    sys.exit(0)


# --- patterns -------------------------------------------------------------------------------

def load_rules(project):
    """(added, exceptions, dev) from rules.md -> ## Secret Files (optional) and ## Dev Access
    (optional); dev = {"files": [...], "prod": [...], "trusted": bool}."""
    dev = {"files": [], "prod": [], "trusted": False, "broken": None, "prod_seen": False}
    f = os.path.join(project, ".claude", "project", "rules.md")
    if not os.path.isfile(f):
        return [], [], dev
    try:
        with open(f, encoding="utf-8", errors="replace") as fh:
            if not re.search(r"(?im)^## +(secret files|dev access)", fh.read()):
                return [], [], dev   # no section: skip the example-regions run (most of a call's cost)
    except Exception:
        pass
    helper = os.path.normpath(os.path.join(HOOK_DIR, "..", "scripts", "example-regions.sh"))
    trusted = False
    text = None
    try:
        r = subprocess.run(["bash", helper, "blank", "markdown", f], capture_output=True, timeout=5)
        if r.returncode == 0:
            text = r.stdout.decode("utf-8", "replace")
            trusted = True
    except Exception:
        text = None
    if text is None:
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except Exception:
            return [], [], dev
    added, exc = [], []
    dev["trusted"] = trusted   # dev access needs the example regions judged (doubt means deny)
    sec = None
    for ln in text.splitlines():
        ln = ln.rstrip("\r")
        if ln.startswith("## "):
            head = ln[3:].strip().lower()
            sec = "secret" if head.startswith("secret files") else \
                  "dev" if head.startswith("dev access") else None
            continue
        if sec is None:
            continue
        if sec == "dev" and not re.match(r"^\s*(>|<!--)", ln):
            # the tripwire, written on any line (bullet, numbered, plain, bold, a table row): a line
            # that names production / live hosts must read as `Production-Hosts: <host>, …` (or
            # `none`), else dev access turns off — doubt means deny, never a dropped tripwire
            plain = re.sub(r"^\s*(?:[-*+]|\d+[.)])\s+", "", ln)
            # emphasis and code marks go, never a `*` of an entry (`prod-*.example.com` is a wildcard)
            plain = re.sub(r"\*\*|__|`", "", plain).replace("|", " ").strip()
            plain = re.sub(r"^\*+|(?<=:)\*+", "", plain).strip()
            # a word, never part of a path or file name (`dev-prod-host.env`)
            if re.search(r"(?i)(?<![\w./-])(prod\w*?|live)[\s_-]+hosts?(?![\w./-])", plain) or \
                    re.match(r"(?i)^(prod\w*|live)(?!\.)[^:]*:", plain):   # not a file name (`prod.env`)
                pm = re.match(r"(?i)^production[ _-]hosts\s*:\s*(.*)$", plain)
                raw = [h.strip() for h in pm.group(1).split(",") if h.strip()] if pm else []
                if pm and len(raw) == 1 and raw[0].strip("()").lower() in ("none", "—", "-"):
                    dev["prod_seen"] = True   # stated: no live host
                    continue
                entries = [norm_host(h) for h in raw]
                if not entries or not all(PROD_ENTRY_RE.match(h) for h in entries):
                    dev["broken"] = ("its production line (`" + plain + "`) cannot be read as "
                                     "`Production-Hosts: <host>, …`")
                dev["prod"] += [h for h in entries if PROD_ENTRY_RE.match(h)]
                dev["prod_seen"] = dev["prod_seen"] or bool(pm and entries)
                continue
        m = re.match(r"^\s*[-*]\s+(.*)$", ln)
        if not m:
            continue
        body = m.group(1).strip()
        if sec == "dev":
            bt = re.match(r"^`([^`]+)`", body)
            if bt:   # a backticked path is always a declaration
                dev["files"].append(bt.group(1).strip())
            elif (len(body.split()) == 1 and not re.search(r"[*?\[]", body)) or \
                    (body.split() and ("/" in body.split()[0] or "." in body.split()[0])):
                dev["files"].append(body.split()[0])   # else a prose bullet: no declaration
            continue
        neg = False
        if body.startswith("!"):
            neg, body = True, body[1:].lstrip()
        bt = re.match(r"^`([^`]+)`", body)
        pat = bt.group(1).strip() if bt else (body.split()[0] if body.split() else "")
        if pat.startswith("!"):
            neg, pat = True, pat[1:]
        if not pat:
            continue
        if neg:
            if trusted:
                exc.append(pat)
        else:
            added.append(pat)
    return added, exc, dev


def git_out(args, cwd, timeout=5):
    """stdout of `git -C CWD ARGS` (bytes), or None when git fails or cannot run."""
    try:
        r = subprocess.run(["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
                            "-C", cwd] + args,
                           capture_output=True, timeout=timeout,
                           env=dict(os.environ, GIT_PAGER="cat", PAGER="cat", GIT_EXTERNAL_DIFF=""))
    except Exception:
        return None
    return r.stdout if r.returncode == 0 else None


def existing_dir(path):
    d = path
    while d and not os.path.isdir(d):
        nd = os.path.dirname(d)
        if nd == d:
            return None
        d = nd
    return d or None


def holds_token(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            data = fh.read(1 << 20)
    except Exception:
        return False
    for line in data.splitlines():
        s = line.strip()
        if not s or s[0] in "#;":
            continue
        m = TOKEN_RE.search(s)
        if m and not VARREF_RE.fullmatch(m.group(2)):
            return True
    return False


class Judge:
    def __init__(self, project, cwd):
        self.project = os.path.normpath(project)
        self.cwd = cwd
        added, exc, self.dev = load_rules(self.project)
        # a declared dev file is a secret for every tool; only a Read of it can reach the human
        self.secret = list(DEFAULT_SECRET) + added + self.dev["files"]
        self.exc = list(DEFAULT_EXCEPT)
        # a project's own exceptions free files under its own roots only, never a `~/` path
        self.exc_project = [e for e in exc if not e.strip().startswith("~")]
        self._roots = None

    def roots(self):
        """The project root and the same directory in every worktree of its repository (a CRAFT
        slice worktree lives outside the project root), plus the cwd's repository top."""
        if self._roots is None:
            rs = [self.project]
            prefix = git_out(["rev-parse", "--show-prefix"], self.project)
            prefix = prefix.decode("utf-8", "replace").strip() if prefix is not None else ""
            wl = git_out(["worktree", "list", "--porcelain"], self.project)
            for ln in (wl or b"").decode("utf-8", "replace").splitlines():
                if ln.startswith("worktree "):
                    rs.append(os.path.normpath(os.path.join(ln[9:], prefix)))
            top = git_out(["rev-parse", "--show-toplevel"], self.cwd) if os.path.isdir(self.cwd) else None
            if top:
                rs.append(os.path.normpath(os.path.join(top.decode("utf-8", "replace").strip(), prefix)))
            self._roots = list(dict.fromkeys(rs))
        return self._roots

    def match(self, pat, absp):
        p = pat.strip().lower()
        if not p:
            return False
        a = absp.lower()
        if p.startswith("~/"):
            return fnmatch.fnmatchcase(a, os.path.expanduser(pat.strip()).lower())
        if p.startswith("./"):
            p = p[2:]
        p = p.rstrip("/")
        if "/" not in p:
            return fnmatch.fnmatchcase(os.path.basename(a), p)
        p = p.lstrip("/")
        for root in self.roots():
            r = root.lower()
            if a.startswith(r + "/") and fnmatch.fnmatchcase(a[len(r) + 1:], p):
                return True
        return False

    def under_roots(self, absp):
        a = absp.lower()
        return any(a.startswith(r.lower() + "/") for r in self.roots())

    def secret_pattern(self, absp):
        """The pattern that makes ABSP (an absolute, normalized path) a secret, or None."""
        if any(self.match(e, absp) for e in self.exc):
            return None
        if self.exc_project and self.under_roots(absp) \
                and any(self.match(e, absp) for e in self.exc_project):
            return None
        for s in self.secret:
            if self.match(s, absp):
                return s
        base = os.path.basename(absp).lower()
        if base in CONTENT_FILES and holds_token(absp):
            return base + " holding a token"
        return None

    def classify(self, absp, must_exist=False):
        """(display, pattern) when ABSP is a secret file (itself or as a symlink's target)."""
        cands = [absp]
        if os.path.islink(absp):
            cands.append(os.path.realpath(absp))
        elif must_exist and not os.path.lexists(absp):
            return None
        for c in cands:
            if os.path.isdir(c):
                continue
            hit = self.secret_pattern(c)
            if hit:
                return (self.display(absp), hit)
        return None

    def display(self, absp):
        if absp.startswith(self.project + "/"):
            return absp[len(self.project) + 1:]
        home = os.path.expanduser("~")
        if absp.startswith(home + "/"):
            return "~/" + absp[len(home) + 1:]
        return absp

    def representatives(self):
        names = [".env", ".env.local", "prod.env", ".envrc", "x.pem", "x.key", "x.p12", "x.pfx",
                 "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519", "auth.json", ".netrc",
                 ".git-credentials", ".npmrc", ".pypirc"]
        for s in self.secret:
            names.append(os.path.basename(s.rstrip("/")).replace("*", "x").replace("?", "x"))
        return names


def absolute(path, base):
    p = os.path.expandvars(os.path.expanduser(path))
    if not os.path.isabs(p):
        p = os.path.join(base, p)
    return os.path.normpath(p)


def walk_secrets(judge, root, file_ok=None, dir_ok=None):
    """Secret files under ROOT (a file or a directory), filtered; raises Deny past the budget."""
    out = []
    if not os.path.isdir(root):
        if os.path.isfile(root) and (file_ok is None or file_ok(root)):
            hit = judge.classify(root)
            if hit:
                out.append(hit)
        return out
    count = 0
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS and (dir_ok is None or dir_ok(x))]
        count += len(dirs) + len(files)
        if count > WALK_BUDGET or time.time() - START > TIME_BUDGET:
            raise Deny("the tree under " + judge.display(root) + " is too large to check for "
                       "secret files. Narrow the path, or search with the Grep tool." + TAIL)
        for fn in files:
            p = os.path.join(d, fn)
            if file_ok is not None and not file_ok(p):
                continue
            hit = judge.classify(p)
            if hit:
                out.append(hit)
                return out
    return out


def brace_expand(g):
    m = re.search(r"\{([^{}]*)\}", g)
    if not m:
        return [g]
    res = []
    for alt in m.group(1).split(","):
        res.extend(brace_expand(g[:m.start()] + alt + g[m.end():]))
    return res


# --- Read / Grep ----------------------------------------------------------------------------

def judge_read(judge, ti, cwd):
    fp = ti.get("file_path") or ""
    if not fp:
        return
    dev = dev_file(judge, absolute(fp, cwd))
    if dev:
        judge_dev_read(judge, *dev)
        return   # remembered: no decision of the guard's, the normal permission flow decides
    hit = judge.classify(absolute(fp, cwd))
    if hit:
        raise Deny(hit[0] + " is a secret file (matches `" + hit[1] + "`)." + TAIL)


# --- dev access (F14, slice-107) ------------------------------------------------------------

DEV_HEADER_RE = re.compile(r"^#\s*craft:dev-access\s+(.*)$")
DEV_LINE_RE = re.compile(r"^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$")
# a URL's authority, scheme-relative (`//host`) included; it may list several hosts (`a:1,b:2`)
URL_AUTH_RE = re.compile(r"(?:[A-Za-z][A-Za-z0-9+.-]*:|(?<![^\s'\"=,;(]))//([^/\s'\"?#]*)")
# keys whose value is a host (or a list of hosts) without a scheme: PGHOST, DB_SERVER, API_ENDPOINT …
HOST_KEY_RE = re.compile(r"(?i)(HOST|HOSTS|HOSTNAME|DOMAIN|SERVER|SERVERS|ENDPOINT|ADDR)$")
PROD_ENTRY_RE = re.compile(r"^(\[[0-9a-f:.]+\]|[^\W_*?.-][\w*?.-]*|[*?][\w*?.-]*)$")


def dev_file(judge, absp):
    """(declared, root, absp) when ABSP is a dev file rules.md declares, under a project root."""
    for decl in judge.dev["files"]:
        d = decl.strip()
        if d.startswith("./"):
            d = d[2:]
        for root in judge.roots():
            if os.path.normpath(os.path.join(root, d)) == absp:
                return (decl, root, absp)
    return None


def idn(h):
    """A host in its ASCII (punycode) form, so `münchen.example` and `xn--mnchen-3ya.example` match."""
    try:
        return h.encode("idna").decode("ascii").lower() if not h.isascii() else h
    except Exception:
        return h


def host_port(h):
    h = idn(h.strip().strip("'\"").lower())
    if h.startswith("["):
        i = h.find("]")
        return h[:i + 1], (h[i + 2:] if h[i + 1:i + 2] == ":" else "")
    if h.count(":") == 1:
        a, b = h.split(":")
        return a.rstrip("."), b
    return h.rstrip("."), ""


def norm_host(h):
    """A Production-Hosts entry as a bare host: no scheme, userinfo, path, port or trailing dot."""
    h = h.strip().strip("'\"`").lower()
    h = re.sub(r"^[a-z][a-z0-9+.-]*://", "", h)
    h = h.split("/")[0].split("@")[-1]
    return host_port(h)[0]


def prod_match(host, pattern):
    if pattern.startswith("["):
        return host == pattern   # an IPv6 literal: `[` is no character class here
    return fnmatch.fnmatchcase(host, pattern)


def value_text(val):
    """A dev-file value as dotenv reads it: a quoted one up to its closing quote (escapes honoured,
    `#` kept), an unquoted one up to an inline ` #` comment; an unclosed quote keeps the whole value."""
    v = val.strip()
    q = re.match(r"""^"((?:[^"\\]|\\.)*)"|^'([^']*)'""", v)
    if q:
        return q.group(1) if q.group(1) is not None else q.group(2)
    if v[:1] in ("'", '"'):
        return v
    return re.split(r"\s+#", v, 1)[0].strip()


def value_hosts(key, val):
    """Every host a dev file's value names: each host of every URL authority, and the value of a
    host key (`PGHOST`, `DB_SERVER`, a comma list). A backslash in a URL is doubt (None)."""
    v = value_text(val)
    found = []
    for m in URL_AUTH_RE.finditer(v):
        if "\\" in m.group(0):
            return None
        auth = m.group(1).rsplit("@", 1)[-1]
        found += [a for a in auth.split(",") if a]
    if HOST_KEY_RE.search(key) and v.lower() not in ("", "null", "none", "false") and not v.startswith("/"):
        # each element of a list: a URL one was read above, every other one is a bare host
        found += [a.split("/")[0].rsplit("@", 1)[-1] for a in re.split(r"[,\s]+", v) if a and "//" not in a]
    return [f.lstrip(".") for f in found if host_port(f.lstrip("."))[0]]   # `:8000` names no host


def host_allowed(h, declared):
    host, port = host_port(h)
    for d in declared:
        dh, dp = host_port(d)
        if dh == host and (not dp or dp == port):
            return True
    return False


def judge_dev_read(judge, decl, root, absp):
    """A Read of a declared dev file: every check passes → Ask (or, for a `remember=always` file
    whose content the human approved before, return: no prompt); any check fails → Deny."""
    info = dev_checks(judge, decl, root, absp)
    if info["remember"] and dev_approved(root, decl, info["digest"]):
        return
    lang = chat_language(judge.project)
    raise Ask(ASK_TEXT[lang].format(name=info["name"], env=info["env"], hosts=", ".join(info["hosts"]))
              + (REMEMBER_TEXT[lang] if info["remember"] else ""))


def approvals_file(root):
    return os.path.join(root, ".craft", "dev-access-approved")


def dev_approved(root, decl, digest):
    try:
        with open(approvals_file(root), encoding="utf-8") as fh:
            return (digest + " " + decl.strip()) in [ln.rstrip("\n") for ln in fh]
    except Exception:
        return False


def dev_checks(judge, decl, root, absp):
    """Every check of a declared dev file; Deny naming the first that fails, else its facts."""
    name = judge.display(absp)
    def no(why):
        raise Deny(name + " is declared for dev access in rules.md, but " + why + " So it stays a "
                   "secret file and is denied. The human fixes the file or its declaration." + TAIL)
    if not judge.dev["trusted"]:
        no("rules.md could not be checked for example regions (scripts/example-regions.sh did not "
           "run), so the declaration cannot be trusted.")
    if judge.dev.get("broken"):
        no(judge.dev["broken"] + ", so the production tripwire cannot work.")
    if not judge.dev.get("prod_seen"):
        no("rules.md names no `Production-Hosts:` line under `## Dev Access` — the tripwire is required "
           "(`- Production-Hosts: none` when no live host exists).")
    d = decl.strip()
    if d.startswith("~") or os.path.isabs(d) or ".." in d.replace("\\", "/").split("/"):
        no("its path is not inside the project (a dev file is named relative to the project root).")
    if os.path.islink(absp) or not os.path.isfile(absp):
        no("it is " + ("a symlink" if os.path.islink(absp) else "not a regular file") + ".")
    if os.path.realpath(absp) != os.path.normpath(os.path.join(os.path.realpath(root), d[2:] if d.startswith("./") else d)):
        no("a directory on its path is a symlink.")
    top = git_out(["rev-parse", "--show-toplevel"], os.path.dirname(absp))
    if top is None:
        no("it is not inside a git repository, so the guard cannot check that it is gitignored.")
    if git_out(["ls-files", "--error-unmatch", "--", absp], os.path.dirname(absp)) is not None:
        no("git tracks it — a dev file must never be committed.")
    if git_out(["check-ignore", "-q", "--", absp], os.path.dirname(absp)) is None:
        no("it is not gitignored — a dev file must never be committed.")
    try:
        if os.path.getsize(absp) > 65536:
            no("it is larger than 64 KB.")
        with open(absp, "rb") as fh:
            raw = fh.read()
        lines = raw.decode("utf-8", errors="strict").splitlines()
    except Deny:
        raise
    except Exception:
        no("it could not be read as UTF-8 text.")
    hm = DEV_HEADER_RE.match(lines[0].strip()) if lines else None
    if not hm:
        no("its first line is not the header `# craft:dev-access environment=<env> hosts=<host,…>`.")
    kv = dict(re.findall(r"([a-z-]+)=(\S+)", hm.group(1)))
    remember = kv.get("remember", "").lower()
    if remember not in ("", "always"):
        no("its header sets `remember=" + remember + "` — the only value is `remember=always`.")
    env = kv.get("environment", "").lower()
    if env not in DEV_ENVIRONMENTS:
        no("its header names the environment `" + (env or "(none)") + "` — only "
           + " / ".join(DEV_ENVIRONMENTS) + " can be dev access.")
    hosts = [h.lower() for h in kv.get("hosts", "").split(",") if h.strip()]
    if not hosts:
        no("its header names no hosts.")
    prod = judge.dev["prod"]
    for h in hosts:
        if any(prod_match(host_port(h)[0], p) for p in prod):
            no("its header names `" + h + "`, which rules.md lists under Production-Hosts.")
    values = {}   # KEY → every value the file sets for it (comments excluded)
    for l in lines[1:]:
        m = DEV_LINE_RE.match(l.strip())
        if m:
            values.setdefault(m.group(1), []).append(m.group(2).strip())

    def resolved(val, depth=0):
        """VAL, or — when it is only `${KEY}` / `$KEY` of a key this file sets — each value of that
        key, followed up to three steps (a reference is checked by the referencing key's rules)."""
        ref = re.fullmatch(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?", value_text(val))
        if not ref or ref.group(1) not in values or depth > 2:
            return [val]
        return [r for v in values[ref.group(1)] for r in resolved(v, depth + 1)]

    for i, ln in enumerate(lines[1:], 2):
        t = ln.strip()
        if not t:
            continue
        prose = False
        if t.startswith("#"):
            # a comment is checked too: a commented-out production value is the commonest paste; a
            # prose comment (a doc link) is checked against Production-Hosts only
            c = t.lstrip("#").strip()
            m = DEV_LINE_RE.match(c)
            key, val = (m.group(1), m.group(2).strip()) if m else ("a comment", c)
            prose = not m
        else:
            m = DEV_LINE_RE.match(t)
            if not m:
                no("line " + str(i) + " is no `KEY=value` line, so the guard cannot check it.")
            key, val = m.group(1), m.group(2).strip()
        for v in resolved(val):
            found = value_hosts(key, v)
            if found is None:
                no("line " + str(i) + " (`" + key + "`) holds a URL with a backslash, which parsers "
                   "read differently, so the guard cannot tell its host.")
            for h in found:
                if prose:
                    bad = any(prod_match(host_port(h)[0], p) for p in prod)
                else:
                    bad = "$" in h or not host_allowed(h, hosts) or \
                        any(prod_match(host_port(h)[0], p) for p in prod)
                if bad:
                    no("line " + str(i) + " (`" + key + "`) points at `" + h + "`, a host outside its "
                       "header's hosts or on Production-Hosts — one such host denies the whole file.")
    return {"name": name, "env": env, "hosts": hosts, "remember": remember == "always",
            "digest": "sha256:" + hashlib.sha256(raw).hexdigest()}


def post_read(ev):
    """PostToolUse (Read): a Read of a `remember=always` dev file ran — only the human's click lets
    one run — so its content hash is recorded; the next Read of the same content asks no more.
    Never prints, never blocks; whatever goes wrong records nothing (the next Read asks)."""
    ti = ev.get("tool_input") or {}
    if ev.get("tool_name") != "Read" or not isinstance(ti, dict) or not ti.get("file_path"):
        return
    cwd = absolute(ev.get("cwd") or os.getcwd(), os.getcwd())
    project = absolute(os.environ.get("CLAUDE_PROJECT_DIR") or cwd, os.getcwd())
    try:   # the cheap test first: most Reads are of no dev file, and a Judge runs example-regions.sh
        with open(os.path.join(project, ".claude", "project", "rules.md"), encoding="utf-8",
                  errors="replace") as fh:
            if os.path.basename(ti["file_path"]) not in fh.read():
                return
    except Exception:
        return
    judge = Judge(project, cwd)
    dev = dev_file(judge, absolute(ti["file_path"], cwd))
    if not dev:
        return
    decl, root, absp = dev
    try:
        info = dev_checks(judge, decl, root, absp)
    except Deny:
        return
    if not info["remember"] or dev_approved(root, decl, info["digest"]):
        return
    f = approvals_file(root)
    try:
        with open(f, encoding="utf-8") as fh:
            keep = [ln.rstrip("\n") for ln in fh if not ln.rstrip("\n").endswith(" " + decl.strip())]
    except Exception:
        keep = []
    os.makedirs(os.path.dirname(f), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(f), prefix=".dev-access-approved.")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write("\n".join(keep + [info["digest"] + " " + decl.strip()]) + "\n")
    os.replace(tmp, f)


# The `ask` reason is the one text the human reads in a prompt: it comes in the chat language.
ASK_TEXT = {
    "en": ("dev access: {name} holds credentials for the `{env}` environment (hosts: {hosts}). Approve "
           "only if these hosts are test systems — never a live one. The values are for use against "
           "those hosts only and never go into code, tests, logs, commits, plans or handoffs (F14)."),
    "de": ("Dev-Zugang: {name} enthält Zugangsdaten für die Umgebung `{env}` (Hosts: {hosts}). Gib nur "
           "frei, wenn diese Hosts Testsysteme sind — nie ein Live-System. Die Werte sind nur für "
           "diese Hosts bestimmt und kommen nie in Code, Tests, Logs, Commits, Pläne oder Handoffs (F14)."),
}
REMEMBER_TEXT = {
    "en": (" This file carries `remember=always`: once you approve, later reads of the same content ask "
           "no more — in later sessions, subagents and headless or autopilot runs too — until it changes."),
    "de": (" Diese Datei trägt `remember=always`: Nach deiner Freigabe fragen spätere Reads desselben "
           "Inhalts nicht mehr — auch in späteren Sessions, Subagenten und headless oder im Autopilot —, "
           "bis sie sich ändert."),
}
MANAGED_SETTINGS = ("/Library/Application Support/ClaudeCode/managed-settings.json",
                    "/etc/claude-code/managed-settings.json",
                    "C:/Program Files/ClaudeCode/managed-settings.json")


def lang_code(v):
    v = (v or "").strip().strip("`'\"").lower()
    if v.startswith("de") or v.startswith("german") or v.startswith("deutsch"):
        return "de"
    return "en" if v else None


def chat_language(project):
    """The chat language: the CRAFT profile's `Chat:` (unless `system`), else Claude Code's
    `language` setting (managed > local > project > user), else the OS UI language, else en."""
    try:
        with open(os.path.join(project, ".claude", "project", "craft-profile.md"),
                  encoding="utf-8", errors="replace") as fh:
            sec = None
            for ln in fh.read().splitlines():
                if ln.startswith("## "):
                    sec = ln[3:].strip().lower()
                    continue
                m = re.match(r"^\s*[-*]\s+\**chat:?\**:?\s*(.*)$", ln, re.I)
                if sec == "operational language" and m:
                    v = m.group(1).strip()
                    if v and not v.lower().startswith("system") and not v.startswith("{{"):
                        return lang_code(v)
    except Exception:
        pass
    home = os.path.expanduser("~")
    for f in MANAGED_SETTINGS + (os.path.join(project, ".claude", "settings.local.json"),
                                 os.path.join(project, ".claude", "settings.json"),
                                 os.path.join(home, ".claude", "settings.json")):
        try:
            with open(f, encoding="utf-8") as fh:
                v = json.load(fh).get("language")
            if isinstance(v, str) and v.strip():
                return lang_code(v)
        except Exception:
            continue
    v = os.environ.get("CRAFT_SECRETS_GUARD_OS_LANG")   # test seam: the OS UI language
    if v is None and sys.platform == "darwin":
        try:
            r = subprocess.run(["defaults", "read", "-g", "AppleLanguages"], capture_output=True,
                               text=True, timeout=2)
            m = re.search(r"[A-Za-z]{2}", r.stdout or "")
            v = m.group(0) if m else None
        except Exception:
            v = None
    if v is None:
        v = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG")
    return lang_code(v) or "en"


def git_unignored(root):
    """The files a search of ROOT reads under git's ignore rules, or None when ROOT is no git
    tree or lies inside an ignored directory (a search given that path reads all of it)."""
    try:
        r = subprocess.run(["git", "-C", root, "check-ignore", "-q", "."], capture_output=True,
                           timeout=5)
        if r.returncode == 0:
            return None
    except Exception:
        return None
    out = git_out(["ls-files", "-z", "-co", "--exclude-standard"], root)
    if out is None:
        return None
    return [os.path.normpath(os.path.join(root, x.decode("utf-8", "replace")))
            for x in out.split(b"\0") if x]


def split_globs(text):
    """The positive globs of a Grep `glob` / rg `-g` value (negations select nothing)."""
    globs = []
    for g in text.split():
        globs.extend(brace_expand(g.strip(",")))
    return [g for g in globs if g and not g.startswith("!")]


def search_tree(judge, root, globs=None, full=False, type_globs=None):
    """(display, pattern) of the first secret file a ripgrep-style search of ROOT would read,
    or None. GLOBS select files and override the ignore rules (ripgrep); FULL means the ignore
    rules do not apply (rg -u / --no-ignore); TYPE_GLOBS is a file-type filter."""
    if not os.path.isdir(root):
        return judge.classify(root) if os.path.lexists(root) else None

    def any_rep(patterns):
        names = judge.representatives()
        return any(fnmatch.fnmatchcase(n, os.path.basename(g.rstrip("/"))) for g in patterns for n in names)

    if type_globs is not None and not any_rep(type_globs):
        return None

    def type_ok(path):
        return type_globs is None or any(fnmatch.fnmatchcase(os.path.basename(path), g) for g in type_globs)

    if globs:
        if not any_rep(globs):
            return None

        def g_ok(path):
            rel = os.path.relpath(path, root)
            for g in globs:
                if "/" in g.strip("/"):
                    if fnmatch.fnmatchcase(rel, g.lstrip("/").replace("**/", "")) or fnmatch.fnmatchcase(rel, g):
                        return type_ok(path)
                elif fnmatch.fnmatchcase(os.path.basename(path), g):
                    return type_ok(path)
            return False
        hits = walk_secrets(judge, root, file_ok=g_ok)
        return hits[0] if hits else None
    files = None if full else git_unignored(root)
    if files is None:
        hits = walk_secrets(judge, root, file_ok=type_ok if type_globs is not None else None)
        return hits[0] if hits else None
    for n, p in enumerate(files):
        if n % 1000 == 999 and (n > WALK_BUDGET or time.time() - START > TIME_BUDGET):
            raise Deny("the tree under " + judge.display(root) + " is too large to check for "
                       "secret files. Narrow the path." + TAIL)
        if not type_ok(p):
            continue
        hit = judge.classify(p)
        if hit:
            return hit
    return None


def judge_grep(judge, ti, cwd):
    root = absolute(ti.get("path") or cwd, cwd)
    if os.path.isfile(root) or (os.path.islink(root) and not os.path.isdir(root)):
        hit = judge.classify(root)
        if hit:
            raise Deny(hit[0] + " is a secret file (matches `" + hit[1] + "`)." + TAIL)
        return
    if not os.path.isdir(root):
        return
    globs = split_globs(ti.get("glob") or "")
    tg = TYPE_GLOBS.get(str(ti.get("type") or "").lower()) if ti.get("type") else None
    hit = search_tree(judge, root, globs, False, tg)
    if hit and globs:
        raise Deny("this Grep would search " + hit[0] + ", a secret file (matches `" + hit[1]
                   + "`) its glob selects. Narrow the glob or the path." + TAIL)
    if hit:
        raise Deny("this Grep would search " + hit[0] + ", a secret file (matches `" + hit[1]
                   + "`) that .gitignore does not exclude (or a path inside an ignored directory, "
                   "which a search given that path reads whole). Narrow the path, or pass a glob "
                   "that leaves it out; whether the file belongs in .gitignore is the human's "
                   "call." + TAIL)


# --- Bash -----------------------------------------------------------------------------------

HEREDOC_RE = re.compile(r"<<(-?)[ \t]*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2")


def heredoc_reader(line, pos, end):
    """The command that reads the heredoc opened at POS..END of LINE (its base name), or ''.
    A shell or interpreter the heredoc's command pipes into (`cat <<EOF | bash`) reads it too."""
    def first(words):
        while words and (ASSIGN_RE.match(words[0]) or words[0] in WRAPPERS):
            words = words[1:]
        return os.path.basename(words[0]) if words else ""
    reader = first(re.split(r"[&;|()]", line[:pos])[-1].split())
    after = line[end:]
    if "|" in after:
        nxt = first(re.split(r"[&;|()]", after.split("|", 1)[1])[0].split())
        if nxt in SHELLS or nxt in INTERPRETERS:
            return nxt
    return reader


def strip_heredocs(cmd):
    """(command without heredoc bodies, shell text to judge, interpreter code to scan).

    A heredoc body is literal text the agent wrote (a commit message, a file it creates), not a
    file it reads — except where an unquoted delimiter lets `$( … )` / backticks expand there,
    and where the body is itself a program: fed to a shell it is judged as a command, fed to an
    interpreter (python3, node, …) its string literals are scanned for secret names."""
    lines = cmd.split("\n")
    out, nested, code, k = [], [], [], 0
    while k < len(lines):
        line = lines[k]
        out.append(line)
        k += 1
        for m in HEREDOC_RE.finditer(line):
            dash, quoted, delim = m.group(1), m.group(2), m.group(3)
            reader = heredoc_reader(line, m.start(), m.end())
            body_lines = []
            while k < len(lines):
                body = lines[k]
                k += 1
                if (body.lstrip("\t") if dash else body).rstrip("\r") == delim:
                    break
                body_lines.append(body)
                if not quoted and ("$(" in body or "`" in body) and reader not in SHELLS:
                    nested.append(body)
            if reader in SHELLS:
                nested.append("\n".join(body_lines))
            elif reader in INTERPRETERS:
                code.append("\n".join(body_lines))
    return "\n".join(out), nested, code


def tokenize(cmd):
    text = cmd.replace("`", " ").replace("\n", " ; ")
    try:
        lex = shlex.shlex(text, posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        return list(lex)
    except ValueError:
        toks = []
        for part in re.split(r"([&;|()<>]+)", text):
            if re.fullmatch(r"[&;|()<>]+", part or ""):
                toks.append(part)
            else:
                toks.extend(w.strip("'\"") for w in part.split())
        return toks


def split_segments(tokens):
    segs, cur = [], []
    for t in tokens:
        if t in SEPARATORS or (t and set(t) <= set(AMP + ";|()") and t not in (AMP + ">", AMP + ">>")):
            if cur:
                segs.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        segs.append(cur)
    return segs


ASSIGN_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
GLOB_CHARS = set("*?[")


def pieces(tok):
    out = {tok}
    for sep in ("=", ":", ","):
        for t in list(out):
            out.update(t.split(sep))
    clean = set()
    for p in out:
        p = p.strip().strip("'\"")
        if p.startswith("$("):
            p = p[2:]
        p = p.rstrip(")")
        if p and p not in ("-", "--"):
            clean.add(p)
    return clean


BRACE_RE = re.compile(r"\{[^{}]*,[^{}]*\}")
# a prefix the guard cannot know (after os.path.expandvars): `$(…)`, `${…}`, `$UNSET`, `` `…` ``
UNKNOWN_RE = re.compile(r"\$\([^()]*\)|\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*|`[^`]*`")
# an unquoted substitution glued to a path (`$(pwd)/.env`): the tokenizer would split it apart
SUBST_SLASH_RE = re.compile(r"\$\(([^()]*)\)(?=/)|`([^`]*)`(?=/)")
PS_VALUE_OPTS = {"-o", "-O", "-p", "-u", "-U", "-g", "-G", "-t", "-C", "-q", "--format", "--pid",
                 "--user", "--sort"}
LITERAL_RE = re.compile(r"""(['"`])((?:(?!\1).){1,4096}?)\1""")
PROC_ENVIRON_RE = re.compile(r"/proc/[^/\s]+/environ")
GREP_PATTERN_OPTS = ("--include", "--exclude", "--exclude-dir", "--glob", "--iglob")
RG_SHORT_VALUE = set("ABCefgjmMrtTEd")
RG_LONG_VALUE = {"--regexp", "--file", "--glob", "--iglob", "--type", "--type-not", "--type-add",
                 "--max-count", "--max-depth", "--after-context", "--before-context", "--context",
                 "--replace", "--encoding", "--threads", "--max-columns", "--pre", "--pre-glob",
                 "--ignore-file", "--sort", "--sortr", "--colors", "--color", "--path-separator",
                 "--max-filesize", "--context-separator", "--field-match-separator", "--engine"}
RG_FULL = {"--no-ignore", "--no-ignore-vcs", "--no-ignore-dot", "--no-ignore-parent",
           "--no-ignore-global", "--no-ignore-files", "--no-ignore-exclude", "--unrestricted"}


# The Bash words stage 1 does not judge (header: WHAT IS DENIED → Bash, F15): the `--dev-file` and `--secret-files`
# values of a plain call of CRAFT's onboarding helper. Returns the command with them replaced, or None when it does not
# qualify.
SETUP_SPECIAL = set("&`$<>|;(){}\\#*?[")   # outside quotes
SETUP_SPECIAL_DQ = set("`$\\")              # inside double quotes (single quotes: nothing is special)
SETUP_VALUED = ("--dev-file", "--secret-files")


def setup_plain(cmd):
    """True when CMD makes the shell do nothing but run one command: no special character outside quotes, none of
    `$` `` ` `` `\\` inside double quotes, every quote closed, no line break anywhere."""
    if "\n" in cmd or "\r" in cmd:
        return False
    q = None
    for ch in cmd:
        if q == "'":
            q = None if ch == "'" else q
        elif q == '"':
            if ch == '"':
                q = None
            elif ch in SETUP_SPECIAL_DQ:
                return False
        elif ch in "'\"":
            q = ch
        elif ch in SETUP_SPECIAL:
            return False
    return q is None


def setup_values_exempt(cmd, cwd):
    if not setup_plain(cmd):
        return None
    try:
        w = shlex.split(cmd)
    except ValueError:
        return None
    if len(w) < 4 or os.path.basename(w[0]) != "bash" or (w[0] != "bash" and not os.path.isabs(w[0])):
        return None
    own = os.path.realpath(os.path.join(HOOK_DIR, "..", "scripts", "secrets-setup.sh"))
    script = os.path.realpath(absolute(w[1], cwd))
    if script != own or not os.path.isfile(own):
        return None
    replaced = 0
    for opt in SETUP_VALUED:
        hits = [k for k in range(2, len(w)) if w[k] == opt]
        if not hits:
            continue
        if len(hits) != 1 or hits[0] + 1 >= len(w):
            return None
        value = w[hits[0] + 1]
        if not value or value.startswith("-") or \
                (opt == "--dev-file" and any(c in GLOB_CHARS for c in value)):
            return None
        w[hits[0] + 1] = "CRAFT_SETUP_VALUE"
        replaced += 1
    return shlex.join(w) if replaced else None


class BashJudge:
    def __init__(self, judge, cwd):
        self.judge = judge
        self.cwd = cwd
        self.cwd_doubt = False   # a `cd` the guard could not follow: relative words are judged
                                 # against every project root as well

    def bases(self, p):
        if os.path.isabs(os.path.expanduser(p)) or not self.cwd_doubt:
            return [self.cwd]
        return [self.cwd] + [r for r in self.judge.roots() if r != self.cwd]

    def name_hit(self, tok):
        """Stage 1: TOK names an existing secret file (or a glob that expands to one)."""
        words = brace_expand(tok) if BRACE_RE.search(tok) else [tok]
        for w in words:
            whole_word = w.strip("'\"")
            for p in pieces(w):
                if p.startswith("-") and "=" not in p:
                    continue
                is_glob = any(c in GLOB_CHARS for c in p)
                # the shell expands a whole word only: `--exclude=.env*` stays a pattern
                if is_glob and p != whole_word:
                    continue
                for base in self.bases(p):
                    if is_glob:
                        for i, x in enumerate(glob.iglob(absolute(p, base))):
                            if i > 2000:
                                break
                            hit = self.judge.classify(os.path.normpath(x), must_exist=True)
                            if hit:
                                return hit
                        continue
                    hit = self.judge.classify(absolute(p, base), must_exist=True)
                    if hit:
                        return hit
        return None

    def run(self, cmd, depth=0):
        if depth > 3:
            raise Deny("this command nests shells, substitutions or eval too deeply to be judged, "
                       "so it is denied (doubt means deny). Write it flatter." + TAIL)
        cmd, nested, code = strip_heredocs(cmd)
        for body in nested:
            self.run(body, depth + 1)
        for c in code:
            self.scan_code(c)
        def glued(m):   # judge the substitution, keep an unknown prefix in its place
            self.run(m.group(1) if m.group(1) is not None else m.group(2), depth + 1)
            return "${CRAFT_UNKNOWN_PREFIX}"
        cmd = SUBST_SLASH_RE.sub(glued, cmd)
        for inner in re.findall(r"`([^`]*)`", cmd):
            self.run(inner, depth + 1)
        segs = split_segments(tokenize(cmd))
        producer = None
        for seg in segs:
            w = self.command_words(seg)
            if w and os.path.basename(w[0]) == "find":
                producer = ("find", w[1:])
                break
            if w and os.path.basename(w[0]) == "git" and "ls-files" in w[1:4]:
                producer = ("git", w[w.index("ls-files") + 1:])
                break
        for seg in segs:
            self.segment(seg, depth, producer)

    def command_words(self, words):
        i = 0
        while i < len(words) and ASSIGN_RE.match(words[i]):
            i += 1
        rest = words[i:]
        while rest and rest[0] in WRAPPERS:
            rest = rest[1:]
            while rest and rest[0].startswith("-"):
                rest = rest[1:]
        return rest

    def unknown_prefix_hit(self, w):
        """A word whose prefix the guard cannot know (`$(pwd)/.env`, `"$D"/.env`, `${D:-.}/.env`):
        the path after the last unknown part is judged under every project root and the cwd."""
        for part in [w] + w.split("=")[1:]:
            x = os.path.expandvars(part.strip("'\""))
            last = None
            for m in UNKNOWN_RE.finditer(x):
                last = m
            if last is None:
                continue
            tail = x[last.end():]
            if not tail.startswith("/") or not tail.strip("/"):
                continue
            for r in [self.cwd] + self.judge.roots():
                hit = self.judge.classify(os.path.normpath(os.path.join(r, tail.lstrip("/"))),
                                          must_exist=True)
                if hit:
                    return hit
        return None

    def scan_code(self, code):
        """Interpreter code (python3 -c, node -e, a heredoc fed to python3, MCP code …): a string
        literal (quotes or a JS template) that names an existing secret file."""
        for m in LITERAL_RE.finditer(code):
            hit = self.name_hit(m.group(2)) or self.unknown_prefix_hit(m.group(2))
            if hit:
                raise Deny("a string in this program's code names " + hit[0] + ", a secret file "
                           "(matches `" + hit[1] + "`)." + TAIL)

    def segment(self, words, depth, producer):
        # nested command text: $( … ) or a quoted command string
        for w in words:
            if "$(" in w:
                self.run(w.replace("$(", " ; ( ").replace(")", " ) "), depth + 1)
        i = 0
        while i < len(words) and ASSIGN_RE.match(words[i]):
            self.stage1_word(words[i])
            i += 1
        rest = self.command_words(words)
        if not rest:
            return
        cmd = os.path.basename(rest[0])
        args = rest[1:]

        if cmd == "cd" or cmd == "pushd":
            target = next((a for a in args if not a.startswith("-")), "~")
            if "$" in target or "`" in target:
                self.cwd_doubt = True
            else:
                self.cwd = absolute(target, self.cwd)   # also a directory made earlier in the command
            return

        # stage 2: environment dumps
        if cmd == "env":
            j = 0
            while j < len(args) and (args[j].startswith("-") or ASSIGN_RE.match(args[j])):
                if args[j] in ("-u", "--unset", "-C", "--chdir", "-S", "--split-string"):
                    j += 1
                j += 1
            if j >= len(args):
                raise Deny("`env` with no command prints the environment, which can hold secrets."
                           + TAIL)
            return self.segment(args[j:], depth, producer)
        if cmd == "printenv" and not [a for a in args if not a.startswith("-")]:
            raise Deny("`printenv` with no name prints the environment, which can hold secrets." + TAIL)
        if cmd in ("set", "export") and (not args or args == ["-p"]):
            raise Deny("`" + " ".join([cmd] + args) + "` prints the environment, which can hold secrets."
                       + TAIL)
        if cmd in ("declare", "typeset") and args and all(a.startswith("-") for a in args) \
                and any(("p" in a or "x" in a) for a in args):
            raise Deny("`" + " ".join([cmd] + args) + "` prints the environment, which can hold secrets."
                       + TAIL)
        if (cmd == "docker" and "compose" in args and "config" in args) or \
                (cmd == "docker-compose" and "config" in args):
            raise Deny("`" + cmd + (" compose" if cmd == "docker" else "") + " config` prints the resolved environment, which can "
                       "hold secrets." + TAIL)
        if cmd == "ps" and self.ps_environ(args):
            raise Deny("`ps` with the environment option prints other processes' environments, "
                       "which can hold secrets." + TAIL)

        if cmd in SHELLS and "<<<" in args[:-1]:
            self.run(args[args.index("<<<") + 1], depth + 1)   # `bash <<< "…"` runs the string
        if cmd in SHELLS or cmd == "eval":
            k = 0
            while k < len(args):
                if cmd == "eval" or args[k] == "-c" or (args[k].startswith("-") and "c" in args[k][1:]
                                                       and not args[k].startswith("--")):
                    script = args[k] if cmd == "eval" else (args[k + 1] if k + 1 < len(args) else "")
                    self.run(script, depth + 1)
                    if cmd != "eval":
                        break
                k += 1

        if re.sub(r"[0-9.]+$", "", cmd) in INTERPRETERS:
            for a in args:
                self.scan_code(a)

        # stage 3: recursive reads; their pattern arguments are never file reads
        skip = set()
        if cmd in GREP_CMDS:
            skip = self.grep(args)
        elif cmd == "rg":
            skip = self.rg(args)
        elif cmd == "find":
            self.find(args)
        elif cmd == "xargs":
            self.xargs(args, producer)

        # stage 1: names
        if cmd in METADATA_CMDS or cmd in PRINT_CMDS:
            return self.redirect_reads(args)
        if cmd == "git":
            if self.git(args):
                return self.redirect_reads(args)
        if cmd in COPY_CMDS:
            nonopt = [k for k, a in enumerate(args) if not a.startswith("-")]
            if "-t" not in args and not any(a.startswith("--target-directory") for a in args) and nonopt:
                skip.add(nonopt[-1])
        k = 0
        while k < len(args):
            a = args[k]
            if a in WRITE_REDIRS or a in ("<<", "<<-"):
                k += 2
                continue
            if k not in skip:
                self.stage1_word(a)
            k += 1

    def ps_environ(self, args):
        """`ps` with its environment option: a BSD option word (no dash) holding `e` as the first
        argument (`ps eww`, `ps auxe`), or macOS `-E` in a dash cluster; option values (`-o
        pid,user,command`) are no option words."""
        if args and not args[0].startswith("-") and "e" in args[0]:
            return True
        k = 0
        while k < len(args):
            a = args[k]
            if a in PS_VALUE_OPTS:
                k += 2
                continue
            if a.startswith("-") and not a.startswith("--") and "E" in a[1:]:
                return True
            k += 1
        return False

    def redirect_reads(self, args):
        for k, a in enumerate(args):
            if a == "<" and k + 1 < len(args):
                self.stage1_word(args[k + 1])

    def stage1_word(self, w):
        if w in ("<", "<<<"):
            return
        if PROC_ENVIRON_RE.search(w):
            raise Deny("`" + w + "` is a process environment, which can hold secrets." + TAIL)
        hit = self.name_hit(w)
        if hit:
            raise Deny(hit[0] + " is a secret file (matches `" + hit[1] + "`)." + TAIL)
        hit = self.unknown_prefix_hit(w)
        if hit:
            raise Deny("`" + w + "` can name " + hit[0] + ", a secret file (matches `" + hit[1]
                       + "`); the guard cannot tell where its prefix points, so it is denied." + TAIL)

    # -- git ----------------------------------------------------------------------------------
    def git(self, args):
        """Judge a git command; True when it only touches metadata (stage 1 skips its words)."""
        k, cwd, gopts = 0, self.cwd, []
        while k < len(args) and args[k].startswith("-"):
            a = args[k]
            if a == "-C" and k + 1 < len(args):
                cwd = absolute(args[k + 1], cwd)
                k += 2
                continue
            if a in ("-c", "--git-dir", "--work-tree", "--namespace") and k + 1 < len(args):
                if a != "-c":
                    gopts += [a, args[k + 1]]
                k += 2
                continue
            if a.startswith("--git-dir=") or a.startswith("--work-tree="):
                gopts.append(a)
            if a.startswith("--exec-path") or a.startswith("--config-env"):
                raise Deny("`git " + a + "` changes which programs git runs, so the guard does not "
                           "judge this command by running git, and denies it. Leave the option out."
                           + TAIL)
            k += 1
        if k >= len(args):
            return True
        sub, rest = args[k], args[k + 1:]
        if sub in GIT_METADATA:
            return True
        if sub in ("show", "cat-file"):
            self.git_blob(cwd, gopts, rest)
        if sub == "stash" and rest[:1] == ["show"]:
            self.git_content(cwd, gopts, "stash", rest[1:])
        elif sub in GIT_CONTENT:
            self.git_content(cwd, gopts, sub, rest)
        return False

    def git_unsafe(self, rest, sub):
        """The first option that makes git write a file or run a program: a long one, an
        abbreviation of one (git accepts unambiguous prefixes), or — for git grep — a short
        cluster holding `-O<pager>` before any option that takes a value (`-nFOO` is -n -F OO)."""
        for a in rest:
            if a == "--":
                break
            if a.startswith("--"):
                name = a.split("=", 1)[0]
                if name in GIT_SAFE_LONG:
                    continue
                body = name[2:]
                for u in GIT_UNSAFE_LONG:
                    if body and (u[2:].startswith(body) or body.startswith(u[2:])):
                        return a
            elif sub == "grep" and a.startswith("-") and len(a) > 1:
                for c in a[1:]:
                    if c == "O":
                        return a
                    if c in "efmABC":
                        break
        return None

    def git_top(self, cwd, gopts):
        out = git_out(gopts + ["rev-parse", "--show-toplevel"], cwd) if os.path.isdir(cwd) else None
        return out.decode("utf-8", "replace").strip() if out else None

    def git_blob(self, cwd, gopts, rest):
        """`git show <rev>:<path>` / `git cat-file -p <rev>:<path>` print a file from history,
        whether or not it still exists: judged by its name."""
        top = None
        for a in rest:
            if a == "--":
                break   # pathspecs follow, e.g. `':!config/dev.pem'`
            if a.startswith("-") or a.startswith(":/") or ":" not in a:
                continue   # `:/<text>` names a commit by its message, not a blob
            if a[:2] in (":!", ":^", ":("):
                continue
            path = a.split(":", 1)[1]
            if not path:
                continue
            if top is None:
                top = self.git_top(cwd, gopts) or cwd
            base = cwd if path.startswith("./") or path.startswith("../") else top
            absp = os.path.normpath(os.path.join(base, path))
            hit = self.judge.secret_pattern(absp)
            if hit:
                raise Deny("`" + a + "` prints " + self.judge.display(absp) + " from git, a secret "
                           "file (matches `" + hit + "`)." + TAIL)

    def git_content(self, cwd, gopts, sub, rest):
        """diff / show / log -p / stash show -p / grep print the content of the files they touch:
        the same command is run with --name-only (grep: -l) and every path it names is judged."""
        patch = any(a in GIT_PATCH_OPTS or re.match(r"-U[0-9]*$", a) or a.startswith("-L")
                    or a.startswith("--unified") for a in rest)
        if sub == "stash" and not patch and not any(a.startswith("-") for a in rest):
            # stash.showPatch applies only when no diff option is given
            cfg = git_out(gopts + ["config", "--bool", "stash.showPatch"], cwd) if os.path.isdir(cwd) else None
            patch = cfg is not None and cfg.strip() == b"true"
        if sub in ("log", "whatchanged", "stash") and not patch:
            return
        if sub in ("diff", "show") and not patch and any(a in GIT_NAMES_ONLY for a in rest):
            return
        if "--quiet" in rest:
            return   # prints nothing
        if not os.path.isdir(cwd) or git_out(gopts + ["rev-parse", "--git-dir"], cwd) is None:
            if not (sub == "diff" and "--no-index" in rest):
                return   # no repository: the command itself fails and prints nothing
        bad = self.git_unsafe(rest, sub)
        if bad:
            raise Deny("this `git " + sub + "` carries `" + bad + "`, an option (or an abbreviation of "
                       "one) that makes git write a file or run a program. The guard never runs "
                       "such a command to check which files it prints, so it is denied. Leave the "
                       "option out." + TAIL)
        safe = list(rest)
        cut = safe.index("--") if "--" in safe else len(safe)
        if sub == "show":
            # `<rev>:<path>` prints a blob: git_blob judged it by its name; probing it would read
            # the blob's content as paths
            head = [a for a in safe[:cut] if a.startswith("-") or a.startswith(":/") or ":" not in a]
            if len(head) < cut and not [a for a in head if not a.startswith("-")] and cut == len(safe):
                return
            safe = head + safe[cut:]
            cut = len(head)
        if sub == "grep":
            # git grep stops reading options at its pattern: ours go first; output modes that
            # contradict -l are left out
            keep = [a for a in safe if a not in ("-c", "--count", "-L", "--files-without-match",
                                                 "-q", "--quiet", "-o", "--only-matching")]
            probe = ["grep", "-l", "-z", "--no-textconv"] + keep
            base = None if "--full-name" in safe else cwd
        else:
            words = ["stash", "show"] if sub == "stash" else [sub]
            extra = ["--name-only", "-z", "--no-ext-diff", "--no-textconv", "--no-relative"]
            if sub in ("show", "log", "whatchanged"):
                extra.append("--format=")
            probe = words + safe[:cut] + extra + safe[cut:]
            base = None
        try:
            r = subprocess.run(["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
                                "-C", cwd] + gopts + probe,
                               capture_output=True, timeout=6,
                               env=dict(os.environ, GIT_PAGER="cat", PAGER="cat",
                                        GIT_EXTERNAL_DIFF=""))
        except Exception:
            r = None
        # exit 1 is no failure for a grep without a match, nor for a diff that reports differences
        diff_status = sub == "diff" and ("--exit-code" in rest or "--no-index" in rest)
        ok = r is not None and (r.returncode == 0 or (r.returncode == 1 and (diff_status or (sub == "grep" and not r.stdout))))
        if not ok:
            raise Deny("the guard could not tell which files this `git " + sub + "` prints (the "
                       "check timed out or failed), so it is denied. Narrow it — a revision range, "
                       "-n, or a pathspec." + TAIL)
        if base is None:
            base = self.git_top(cwd, gopts) or cwd
        for raw in re.split(b"[\0\n]", r.stdout):
            name = raw.decode("utf-8", "replace").strip()
            if not name:
                continue
            # git grep over a revision prints `<rev>:<path>`: judge the path part too
            cands = [name] + ([name.split(":", 1)[1]] if sub == "grep" and ":" in name else [])
            hit = None
            for c in cands:
                absp = os.path.normpath(os.path.join(base, c))
                hit = self.judge.secret_pattern(absp)
                if hit:
                    break
            if hit:
                rel = self.judge.display(absp)
                raise Deny("this `git " + sub + "` would print the content of " + rel + ", a secret "
                           "file (matches `" + hit + "`). Leave it out with a pathspec, e.g. "
                           "`-- . ':!" + os.path.relpath(absp, cwd) + "'`." + TAIL)

    # -- grep -r ------------------------------------------------------------------------------
    def grep(self, args):
        """Judge a grep; returns the argument indices that are patterns, not files."""
        recursive, has_e = False, False
        inc, exc, exd, pos, skip = [], [], [], [], set()
        k = 0
        while k < len(args):
            a = args[k]
            if a == "--":
                pos.extend(range(k + 1, len(args)))
                break
            if a.startswith("--"):
                name, eq, val = a.partition("=")
                if name in ("--recursive", "--dereference-recursive"):
                    recursive = True
                elif name in ("--directories",):
                    v = val if eq else (args[k + 1] if k + 1 < len(args) else "")
                    recursive = recursive or v == "recurse"
                    k += 0 if eq else 1
                elif name in ("--include", "--exclude", "--exclude-dir"):
                    v = val if eq else (args[k + 1] if k + 1 < len(args) else "")
                    {"--include": inc, "--exclude": exc, "--exclude-dir": exd}[name].append(v)
                    skip.add(k)
                    if not eq:
                        skip.add(k + 1)
                        k += 1
                elif name in ("--regexp", "--file"):
                    has_e = True
                    if name == "--regexp":
                        skip.add(k)
                        if not eq:
                            skip.add(k + 1)
                    k += 0 if eq else 1
                elif name in ("--max-count", "--after-context", "--before-context", "--context",
                              "--devices", "--label", "--color", "--colour", "--binary-files"):
                    k += 0 if eq else 1
            elif a.startswith("-") and len(a) > 1:
                j = 1
                while j < len(a):
                    c = a[j]
                    if c in "rR":
                        recursive = True
                    if c in GREP_ARG_SHORT:
                        v = a[j + 1:] or (args[k + 1] if k + 1 < len(args) else "")
                        if not a[j + 1:]:
                            k += 1
                            if c == "e":
                                skip.add(k)
                        if c in "ef":
                            has_e = True
                        if c == "d" and v == "recurse":
                            recursive = True
                        break
                    j += 1
            else:
                pos.append(k)
            k += 1
        if not has_e and pos:
            skip.add(pos[0])
            pos = pos[1:]
        if not recursive:
            return skip
        roots = [args[p] for p in pos] or ["."]

        def f_ok(p):
            b = os.path.basename(p)
            if inc and not any(fnmatch.fnmatchcase(b, g) for g in inc):
                return False
            return not any(fnmatch.fnmatchcase(b, g) for g in exc)

        def d_ok(dname):
            return not any(fnmatch.fnmatchcase(dname, g) for g in exd)

        for r in roots:
            hits = walk_secrets(self.judge, absolute(r, self.cwd), f_ok, d_ok)
            if hits:
                raise Deny("this recursive grep would read " + hits[0][0] + ", a secret file "
                           "(matches `" + hits[0][1] + "`). Search with the Grep tool, exclude it "
                           "(--exclude), or narrow the path." + TAIL)
        return skip

    # -- rg -----------------------------------------------------------------------------------
    def rg(self, args):
        """Judge a ripgrep run like the Grep tool; returns the indices of pattern arguments."""
        pos, globs, types, skip = [], [], [], set()
        full, has_e, names_only = False, False, False
        k = 0
        while k < len(args):
            a = args[k]
            if a == "--":
                pos.extend(range(k + 1, len(args)))
                break
            if a.startswith("--"):
                name, eq, val = a.partition("=")
                takes = name in RG_LONG_VALUE
                v = val if eq else (args[k + 1] if takes and k + 1 < len(args) else "")
                if name in ("--glob", "--iglob"):
                    globs.append(v)
                elif name in ("--regexp", "--file"):
                    has_e = True
                elif name == "--type":
                    types.append(v)
                elif name in RG_FULL:
                    full = True
                elif name in ("--files", "--type-list"):
                    names_only = True
                if name in ("--glob", "--iglob", "--regexp"):
                    skip.add(k)
                    if not eq:
                        skip.add(k + 1)
                if takes and not eq:
                    k += 1
            elif a.startswith("-") and len(a) > 1:
                j = 1
                while j < len(a):
                    c = a[j]
                    if c == "u":
                        full = True
                    if c in RG_SHORT_VALUE:
                        v = a[j + 1:] or (args[k + 1] if k + 1 < len(args) else "")
                        if not a[j + 1:]:
                            k += 1
                            if c in "eg":
                                skip.add(k)
                        if c == "g":
                            globs.append(v)
                        if c in "ef":
                            has_e = True
                        if c == "t":
                            types.append(v)
                        break
                    j += 1
            else:
                pos.append(k)
            k += 1
        if not has_e and pos and not names_only:
            skip.add(pos[0])
            pos = pos[1:]
        if names_only:
            return skip
        tg = None
        if types and all(t.lower() in TYPE_GLOBS for t in types):
            tg = [g for t in types for g in TYPE_GLOBS[t.lower()]]
        gl = split_globs(" ".join(globs))
        for r in ([args[p] for p in pos] or ["."]):
            hit = search_tree(self.judge, absolute(r, self.cwd), gl, full, tg)
            if hit:
                raise Deny("this rg would search " + hit[0] + ", a secret file (matches `" + hit[1]
                           + "`). Leave it out (--glob '!" + os.path.basename(hit[0]) + "') or "
                           "narrow the path." + TAIL)
        return skip

    # -- find -exec ---------------------------------------------------------------------------
    def find_roots(self, args):
        roots, k = [], 0
        while k < len(args) and args[k] in ("-H", "-L", "-P"):
            k += 1
        while k < len(args) and not args[k].startswith("-") and args[k] not in ("(", "!", "\\("):
            roots.append(args[k])
            k += 1
        return (roots or ["."]), args[k:]

    def find_filter(self, expr):
        """A file filter from a find expression's -name / -iname (only when it has no -o / !)."""
        simple = not any(a in ("-o", "-or", "!", "-not") for a in expr)
        names = [(a, expr[k + 1]) for k, a in enumerate(expr)
                 if a in ("-name", "-iname") and k + 1 < len(expr)]
        if not simple or not names:
            return None

        def f_ok(p):
            b = os.path.basename(p)
            return all(fnmatch.fnmatchcase(b.lower() if o == "-iname" else b,
                                           g.lower() if o == "-iname" else g) for o, g in names)
        return f_ok

    def find(self, args):
        roots, expr = self.find_roots(args)
        reads = False
        for k, a in enumerate(expr):
            if a in ("-exec", "-execdir", "-ok", "-okdir") and k + 1 < len(expr):
                if os.path.basename(expr[k + 1]) not in FIND_HARMLESS:
                    reads = True
        if not reads:
            return
        f_ok = self.find_filter(expr)
        for r in roots:
            hits = walk_secrets(self.judge, absolute(r, self.cwd), f_ok)
            if hits:
                raise Deny("this find -exec would read " + hits[0][0] + ", a secret file (matches `"
                           + hits[0][1] + "`). Search with the Grep tool, or narrow the path or "
                           "-name." + TAIL)

    def xargs(self, args, producer):
        k = 0
        while k < len(args) and args[k].startswith("-"):
            if args[k] in ("-I", "-n", "-L", "-P", "-s", "-d", "-E", "-a"):
                k += 1
            k += 1
        sub = os.path.basename(args[k]) if k < len(args) else "echo"
        if sub in FIND_HARMLESS:
            return
        hits = []
        if producer and producer[0] == "git":
            hits = self.ls_files_secrets(producer[1])
        else:
            roots, f_ok = ["."], None
            if producer and producer[0] == "find":
                roots, expr = self.find_roots(producer[1])
                f_ok = self.find_filter(expr)
            for r in roots:
                hits = walk_secrets(self.judge, absolute(r, self.cwd), f_ok)
                if hits:
                    break
        if hits:
            raise Deny("this xargs " + sub + " may read " + hits[0][0] + ", a secret file "
                       "(matches `" + hits[0][1] + "`). Name the files explicitly, or search "
                       "with the Grep tool." + TAIL)

    def ls_files_secrets(self, ls_args):
        """Secret files a `git ls-files [args]` feeding xargs would list."""
        others = any(a in ("-o", "--others") or (a.startswith("-") and not a.startswith("--") and "o" in a)
                     for a in ls_args)
        specs = [a for a in ls_args if not a.startswith("-")]
        cmd = ["ls-files", "-z"] + (["-co", "--exclude-standard"] if others else []) + ["--"] + specs
        out = git_out(cmd, self.cwd)
        if out is None:
            return walk_secrets(self.judge, self.cwd)
        for n, x in enumerate(out.split(b"\0")):
            if not x:
                continue
            if n > WALK_BUDGET or (n % 1000 == 999 and time.time() - START > TIME_BUDGET):
                raise Deny("the file list is too large to check for secret files. Narrow it."
                           + TAIL)
            hit = self.judge.classify(os.path.normpath(os.path.join(self.cwd, x.decode("utf-8", "replace"))))
            if hit:
                return [hit]
        return []


# --- MCP tools ------------------------------------------------------------------------------

MCP_PATH_KEYS = {"file_path", "filepath", "path", "paths", "file", "files", "filename",
                 "relative_path", "relativepath", "pathinproject", "absolute_path"}
MCP_COMMAND_KEYS = {"command", "cmd", "script", "shell_command", "commands"}
SHELL_LANGS = {"", "shell", "bash", "sh", "zsh"}


def judge_mcp(judge, tool, ti, cwd):
    """An MCP tool's arguments: a path is judged like a Read (a directory like a Grep over it),
    a shell command like Bash, other code by its string literals."""
    def path_check(v):
        v = v.strip()
        if v.startswith("file://"):
            v = v[7:]
        if not v or "\n" in v or len(v) > 4096:
            return
        absp = absolute(v, cwd)
        hit = search_tree(judge, absp) if os.path.isdir(absp) else judge.classify(absp)
        if hit:
            raise Deny("this " + tool + " call would reach " + hit[0] + ", a secret file "
                       "(matches `" + hit[1] + "`)." + TAIL)

    def visit(obj, depth):
        if depth > 6:
            raise Deny("the arguments of this " + tool + " call nest too deeply to be judged, so "
                       "it is denied (doubt means deny)." + TAIL)
        if isinstance(obj, list):
            for x in obj:
                visit(x, depth + 1)
            return
        if not isinstance(obj, dict):
            return
        lang = str(obj.get("language") or "").lower()
        for key, v in obj.items():
            k = str(key).lower()
            vals = v if isinstance(v, list) else [v]
            for x in vals:
                if isinstance(x, (dict, list)):
                    visit(x, depth + 1)
                elif isinstance(x, str):
                    if k in MCP_PATH_KEYS:
                        path_check(x)
                    elif k in MCP_COMMAND_KEYS or (k == "code" and lang in SHELL_LANGS):
                        BashJudge(judge, cwd).run(x)
                    elif k == "code":
                        BashJudge(judge, cwd).scan_code(x)

    visit(ti, 0)


def main():
    if MODE == "--post-read":
        try:
            ev = json.loads(sys.stdin.read())
            if isinstance(ev, dict):
                post_read(ev)
        except Exception:
            pass
        sys.exit(0)
    try:
        ev = json.loads(sys.stdin.read())
        if not isinstance(ev, dict):
            raise ValueError
    except Exception:
        deny("the tool-call event could not be parsed, so this call cannot be judged and is denied "
             "(fail-closed, F11).")
    tool = ev.get("tool_name") or ""
    ti = ev.get("tool_input") or {}
    mcp = tool.startswith("mcp__")
    if (tool not in ("Read", "Grep", "Bash") and not mcp) or not isinstance(ti, dict):
        sys.exit(0)
    cwd = ev.get("cwd") or os.getcwd()
    project = os.environ.get("CLAUDE_PROJECT_DIR") or cwd
    try:
        cwd = absolute(cwd, os.getcwd())
        judge = Judge(absolute(project, os.getcwd()), cwd)
        if mcp:
            judge_mcp(judge, tool, ti, cwd)
        elif tool == "Read":
            judge_read(judge, ti, cwd)
        elif tool == "Grep":
            judge_grep(judge, ti, cwd)
        else:
            cmd = ti.get("command") or ""
            if cmd:
                BashJudge(judge, cwd).run(setup_values_exempt(cmd, cwd) or cmd)
    except Deny as d:
        deny(str(d))
    except Ask as a:
        ask(str(a))
    except SystemExit:
        raise
    except Exception:
        deny("an internal error kept this call from being judged, so it is denied (fail-closed, "
             "F11).")
    sys.exit(0)


main()
PY

# Test seam: --defaults prints the default lists (SECRET= / EXCEPT= / CONTENT= lines), so the
# harness binds this header to them.
if [ "${1:-}" = "--defaults" ]; then
  python3 -I -c "$PYSRC" "$HOOK_DIR" --defaults
  exit $?
fi

# PostToolUse (dev access, F14): records an approved `remember=always` dev file. Silent, never
# blocks: without python3, or on any error, nothing is recorded and the next Read asks again.
if [ "${1:-}" = "--post-read" ]; then
  input="$(cat)"
  printf '%s' "$input" | python3 -I -c "$PYSRC" "$HOOK_DIR" --post-read >/dev/null 2>&1
  exit 0
fi

input="$(cat)"

# No working python3 (missing, or macOS's /usr/bin/python3 stub without the Command Line Tools):
# every call is denied, Bash included, so the reason itself names the install commands.
NOPY="secrets guard: python3 is missing or does not run, so this call cannot be judged and is denied (fail-closed, F11). The human installs python3 outside this session (macOS: xcode-select --install, or brew install python3; Debian/Ubuntu: sudo apt install python3; Fedora: sudo dnf install python3), then starts a new session."
command -v python3 >/dev/null 2>&1 || deny_static "$NOPY"

out="$(printf '%s' "$input" | python3 -I -c "$PYSRC" "$HOOK_DIR" 2>/dev/null)"
rc=$?
if [ "$rc" -ne 0 ]; then
  python3 -I -c 'pass' >/dev/null 2>&1 || deny_static "$NOPY"
  deny_static "secrets guard: the guard failed, so this call is denied (fail-closed, F11)."
fi
[ -n "$out" ] && printf '%s\n' "$out"
exit 0
