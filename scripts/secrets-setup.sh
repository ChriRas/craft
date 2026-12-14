#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# secrets-setup.sh — write the human's secret-files and dev-access answers into a project (F15, slice-108)
#
# WHY ------------------------------------------------------------------------
# The secrets guard (hooks/secrets-guard.sh, F11 / F14) reads two optional sections of
# .claude/project/rules.md: `## Secret Files` (project patterns) and `## Dev Access` (the dev file of a test
# system, its one exception). A project onboarded before slice-106 has neither, and nobody asked the human.
# /craft:onboard and /craft:prime now ask (references/onboard.md → secrets-setup, the one dialog); this helper
# is what turns the answers into files — the dialog never writes rules.md or the dev file by hand.
#
# WHAT -----------------------------------------------------------------------
#   secrets-setup.sh --check [--project <dir>]
#   secrets-setup.sh --apply [--project <dir>]
#                    [--secret-files none | <pattern>[,<pattern>…]]
#                    [--dev-access none |
#                     --dev-file <path> --environment <env> --hosts <host>[,<host>…]
#                     --production-hosts none | <host>[,<host>…] [--remember]]
#
#   --check   never writes. One line per section, then the summary:
#               SECTION=secret-files STATUS=absent|placeholder|present
#               SECTION=dev-access STATUS=absent|placeholder|present
#               STATUS=present|absent          (absent when either section is missing)
#             A section exists when rules.md holds a `## Secret Files…` / `## Dev Access…` heading outside an
#             example region (scripts/example-regions.sh) — the guard's own heading test. It is `placeholder` when it
#             is byte-equal to the template's section (a fresh render, or an earlier "no"): /craft:prime asks only
#             for an absent section, /craft:onboard also for a placeholder one.
#   --apply   writes only what the answers name; an option left out leaves its section untouched (the dialog's
#             "later"). A section that is `present` is refused; a `placeholder` one is replaced where it stands.
#             Every answer is checked first — any refusal writes nothing at all:
#               --secret-files none          the template's section with its placeholder (a "no": not asked again)
#               --secret-files a,b           the section with one `- \`<pattern>\`` bullet per pattern; an
#                                            exception (`!`) is refused — exceptions stay the human's hand edit
#               --dev-access none            the template's section with its placeholder
#               --dev-file …                 the section declaring `- \`<path>\`` and `- Production-Hosts: …`,
#                                            and the dev file itself: created with its header line only, mode 600
#                                            — or, when it exists, never opened, never changed (which is why the
#                                            guard passes the --dev-file value of a plain call: its header, Bash)
#             Output: SECTION=<s> RESULT=written|untouched; PATTERN=<p> DEFAULT=yes for a written pattern the guard
#             already covers by default (written all the same: the human's answer, word for word); for a dev file
#               DEV_FILE=<path> RESULT=created|exists
#               GITIGNORE=covered|added       (added: a `# CRAFT dev access` block entry in <project>/.gitignore)
#               HEADER=<the header line>      (the line to paste at the top of an existing file)
#               GUARD=ask|deny|allow|error    a real PreToolUse Read event against hooks/secrets-guard.sh
#               REASON=<guard reason>         only for a file this run created (it holds only the header)
#
# Section texts come from templates/rules.md.template (from the heading to the next one), the dev environments
# from `hooks/secrets-guard.sh --defaults` (DEV_ENV=): this helper carries no copy of either. The block is placed
# where the template puts it: Secret Files before Dev Access / Self-Verification Settings, Dev Access after
# Secret Files, else before Self-Verification Settings, else at the end.
#
# The dev file: relative to the project, no `~`, no `..`, no whitespace or backtick, no symlink on the way, its
# directory existing; tracked by git → refused; coverage as scripts/ensure-gitignore.sh judges it (a rule from
# an in-repo .gitignore; a global or .git/info/exclude rule does not count) — absent → appended, negated →
# refused (the project keeps it visible on purpose). An existing file is never read: reading even its first line
# in a script is the detour the secrets rule forbids, so its header is the human's to paste.
#
# EXIT ------------------------------------------------------------------------
#   0  done (--check: both present)        10  --check: a section is missing
#   2  usage                               3   an answer refused (ERROR=<reason>), nothing written
#   4  no .claude/project/rules.md         5   a needed helper / the template failed (ERROR=), nothing written
#   6  a write failed or .gitignore still does not cover the file — ERROR=; what this run wrote before is put back
#      (.gitignore as it was, a dev file it created removed, no temp file left)
#
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "ERROR=python3_missing"; exit 5; }
exec python3 -I - "$HERE" "$@" <<'PY'
import json, os, re, subprocess, sys, tempfile

HERE = sys.argv[1]
ARGS = sys.argv[2:]
ROOT_PLUGIN = os.path.dirname(HERE)
TEMPLATE = os.path.join(ROOT_PLUGIN, "templates", "rules.md.template")
GUARD = os.path.join(ROOT_PLUGIN, "hooks", "secrets-guard.sh")
REGIONS = os.path.join(HERE, "example-regions.sh")
SECTIONS = (("secret-files", "secret files"), ("dev-access", "dev access"))


def out(line):
    print(line, flush=True)


def die(code, reason):
    out("ERROR=" + reason)
    sys.exit(code)


def guard_defaults(key):
    """The guard's --defaults values for KEY (SECRET, DEV_ENV, …); [] when it cannot answer."""
    try:
        r = subprocess.run(["bash", GUARD, "--defaults"], capture_output=True, timeout=10)
        if r.returncode != 0:
            return []
        return [l[len(key) + 1:] for l in r.stdout.decode().splitlines() if l.startswith(key + "=")]
    except Exception:
        return []


# ---- arguments ---------------------------------------------------------------
mode, opts, flags = None, {}, set()
VALUED = ("--project", "--secret-files", "--dev-access", "--dev-file", "--environment", "--hosts",
          "--production-hosts")
i = 0
while i < len(ARGS):
    a = ARGS[i]
    if a in ("--check", "--apply"):
        if mode and mode != a:
            die(2, "usage: --check and --apply exclude each other")
        mode = a
    elif a == "--remember":
        flags.add(a)
    elif a in VALUED:
        if i + 1 >= len(ARGS):
            die(2, "usage: " + a + " needs a value")
        opts[a] = ARGS[i + 1]
        i += 1
    else:
        die(2, "usage: unknown argument " + a)
    i += 1
if not mode:
    die(2, "usage: --check or --apply")

project = os.path.abspath(opts.get("--project") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
rules = os.path.join(project, ".claude", "project", "rules.md")
if not os.path.isfile(rules):
    die(4, "rules_missing:" + rules)


# ---- rules.md: which sections exist -----------------------------------------
def blanked_lines(path):
    try:
        r = subprocess.run(["bash", REGIONS, "blank", "markdown", path], capture_output=True, timeout=10)
    except Exception:
        r = None
    if r is None or r.returncode != 0:
        die(5, "example_regions_failed")
    return r.stdout.decode("utf-8", "replace").split("\n")


def headings(lines):
    """[(index, lowered heading text)] of every `## ` heading."""
    return [(n, l[3:].strip().lower()) for n, l in enumerate(lines) if l.rstrip("\r").startswith("## ")]


# ---- the template's sections -------------------------------------------------
def template_block(word):
    try:
        with open(TEMPLATE, encoding="utf-8") as fh:
            lines = fh.read().split("\n")
    except Exception:
        die(5, "template_unreadable:" + TEMPLATE)
    start = next((n for n, l in enumerate(lines) if l.startswith("## ") and l[3:].strip().lower().startswith(word)),
                 None)
    if start is None:
        die(5, "template_section_missing:" + word)
    end = next((n for n in range(start + 1, len(lines)) if lines[n].startswith("## ")), len(lines))
    block = lines[start:end]
    while block and not block[-1].strip():
        block.pop()
    ph = [n for n, l in enumerate(block) if re.match(r"^\(no .*\)$", l.strip())]
    if len(ph) != 1:
        die(5, "template_placeholder:" + word)
    return block, ph[0]


with open(rules, "rb") as fh:
    raw = fh.read()
try:
    text = raw.decode("utf-8")
except UnicodeDecodeError:
    die(3, "rules_not_utf8")
nl = "\r\n" if "\r\n" in text else "\n"
lines = [l[:-1] if l.endswith("\r") else l for l in text.split("\n")]
trailing = bool(lines) and lines[-1] == ""
if trailing:
    lines.pop()
heads = [(n, h) for n, h in headings(blanked_lines(rules)) if n < len(lines)]


def section_span(word):
    """(start, end) of the first section whose heading starts with WORD — end is the next heading — or None."""
    st = next((n for n, h in heads if h.startswith(word)), None)
    if st is None:
        return None
    return st, next((n for n, _ in heads if n > st), len(lines))


def state(word):
    """absent | placeholder (byte-equal to the template's section: a "no", or a fresh render) | present."""
    span = section_span(word)
    if span is None:
        return "absent"
    body = lines[span[0]:span[1]]
    while body and not body[-1].strip():
        body.pop()
    return "placeholder" if body == template_block(word)[0] else "present"


have = {key: state(word) for key, word in SECTIONS}

if mode == "--check":
    for key, _ in SECTIONS:
        out("SECTION=%s STATUS=%s" % (key, have[key]))
    allp = "absent" not in have.values()
    out("STATUS=" + ("present" if allp else "absent"))
    sys.exit(0 if allp else 10)

# ---- --apply: check every answer before anything is written -----------------
want_secret = opts.get("--secret-files")
want_dev_none = opts.get("--dev-access")
dev_file = opts.get("--dev-file")
dev_opts = [o for o in ("--environment", "--hosts", "--production-hosts") if o in opts] + \
           (["--remember"] if "--remember" in flags else [])

if want_dev_none is not None and want_dev_none != "none":
    die(2, "usage: --dev-access takes only none")
if want_dev_none is not None and (dev_file is not None or dev_opts):
    die(2, "usage: --dev-access none excludes --dev-file and its options")
if dev_file is None and dev_opts:
    die(2, "usage: " + dev_opts[0] + " needs --dev-file")
if want_secret is None and want_dev_none is None and dev_file is None:
    die(2, "usage: --apply needs --secret-files, --dev-access or --dev-file")
if want_secret is not None and have["secret-files"] == "present":
    die(3, "section_present:secret-files")
if (want_dev_none is not None or dev_file is not None) and have["dev-access"] == "present":
    die(3, "section_present:dev-access")


def split_list(value):
    return [p.strip() for p in value.split(",") if p.strip()]


patterns = None
if want_secret is not None:
    if want_secret.strip().lower() == "none":
        patterns = []
    else:
        patterns = split_list(want_secret)
        if not patterns:
            die(3, "secret_files_empty")
        for p in patterns:
            if p.startswith("!"):
                die(3, "secret_files_exception:" + p)
            if re.search(r"[\s`]", p):
                die(3, "secret_files_pattern:" + p)

header = None
if dev_file is not None:
    for o in ("--environment", "--hosts", "--production-hosts"):
        if o not in opts:
            die(2, "usage: --dev-file needs " + o)
    p = dev_file
    if not p or p.startswith("/") or p.startswith("~") or re.search(r"[\s`\\]", p) or \
            ".." in p.split("/") or p.endswith("/"):
        die(3, "dev_file_path:" + p)
    p = os.path.normpath(p)
    if p in (".", "") or p.startswith(".claude/project/"):
        die(3, "dev_file_path:" + dev_file)
    dev_file = p
    envs = guard_defaults("DEV_ENV")
    if not envs:
        die(5, "guard_defaults_failed")
    env = opts["--environment"].strip().lower()
    if env not in envs:
        die(3, "environment:" + (env or "(empty)") + " (one of " + "/".join(envs) + ")")
    hosts = split_list(opts["--hosts"])
    if not hosts or any(re.search(r"[\s`=]", h) for h in hosts):
        die(3, "hosts:" + opts["--hosts"])
    prod_raw = opts["--production-hosts"].strip()
    if prod_raw.lower() == "none":
        prod = "none"
    else:
        plist = split_list(prod_raw)
        if not plist or any(re.search(r"[\s`|]", h) for h in plist):
            die(3, "production_hosts:" + prod_raw)
        prod = ", ".join(plist)
    header = "# craft:dev-access environment=%s hosts=%s%s" % (
        env, ",".join(hosts), " remember=always" if "--remember" in flags else "")

    # the path: inside the project, no symlink on the way, its directory there
    full = os.path.join(project, dev_file)
    parent = os.path.dirname(full)
    if not os.path.isdir(parent):
        die(3, "dev_file_dir_missing:" + os.path.dirname(dev_file))
    if os.path.realpath(parent) != os.path.join(os.path.realpath(project), os.path.dirname(dev_file)).rstrip("/"):
        die(3, "dev_file_symlink:" + dev_file)
    exists = os.path.lexists(full)
    if exists and (os.path.islink(full) or not os.path.isfile(full)):
        die(3, "dev_file_not_regular:" + dev_file)

    def git(*a):
        try:
            return subprocess.run(["git", "-c", "core.fsmonitor=false", "-C", project] + list(a),
                                  capture_output=True, timeout=10)
        except Exception:
            return None

    r = git("rev-parse", "--is-inside-work-tree")
    if r is None or r.returncode != 0 or r.stdout.strip() != b"true":
        die(3, "not_a_git_repo")
    r = git("ls-files", "--", dev_file)
    if r is None or r.returncode != 0:
        die(5, "git_failed")
    if r.stdout.strip():
        die(3, "dev_file_tracked:" + dev_file)

    def classify():
        """covered | negated | absent — scripts/ensure-gitignore.sh's rule: only an in-repo .gitignore counts."""
        r = git("check-ignore", "-v", "--no-index", "--", dev_file)
        if r is None or r.returncode != 0 or not r.stdout.strip():
            return "absent"
        line = r.stdout.decode("utf-8", "replace").splitlines()[0]
        src, _, rest = line.partition(":")
        _, _, rest = rest.partition(":")
        pattern = rest.split("\t", 1)[0]
        if src.startswith("/") or os.path.basename(src) != ".gitignore":
            return "absent"
        return "negated" if pattern.startswith("!") else "covered"

    coverage = classify()
    if coverage == "negated":
        die(3, "dev_file_negated:" + dev_file)


blocks = {}
if patterns is not None:
    b, ph = template_block("secret files")
    if patterns:
        b = b[:ph] + ["- `%s`" % p for p in patterns] + b[ph + 1:]
    blocks["secret-files"] = b
if want_dev_none is not None or dev_file is not None:
    b, ph = template_block("dev access")
    if dev_file is not None:
        b = b[:ph] + ["- `%s`" % dev_file, "- Production-Hosts: " + prod] + b[ph + 1:]
    blocks["dev-access"] = b

# ---- write: .gitignore, the dev file, rules.md --------------------------------
def place(key):
    """index before which KEY's block goes, from the current heads."""
    if key == "secret-files":
        targets = ("dev access", "self-verification settings")
        for n, h in heads:
            if h.startswith(targets):
                return n
        return len(lines)
    sec = next((n for n, h in heads if h.startswith("secret files")), None)
    if sec is not None:
        nxt = next((n for n, _ in heads if n > sec), None)
        return nxt if nxt is not None else len(lines)
    for n, h in heads:
        if h.startswith("self-verification settings"):
            return n
    return len(lines)


def insert(key, block):
    global lines, heads
    word = dict(SECTIONS)[key]
    span = section_span(word)
    if span is not None:   # a placeholder section: replaced where it stands
        at, end = span
        ins = list(block) + ([""] if end < len(lines) else [])
        lines = lines[:at] + ins + lines[end:]
        delta = len(ins) - (end - at)
        heads = [(n + delta if n > at else n, h) for n, h in heads]
        return
    at = place(key)
    ins = list(block) + [""]
    if at > 0 and lines[at - 1].strip():
        ins = [""] + ins
    if at == len(lines):
        while ins and ins[-1] == "":
            ins.pop()
    lines = lines[:at] + ins + lines[at:]
    shift = len(ins)
    heads = sorted([(n + shift if n >= at else n, h) for n, h in heads] +
                   [(at + ins.index(block[0]), block[0][3:].strip().lower())])


gi_path = os.path.join(project, ".gitignore")
gi_before = None
gi_existed = os.path.isfile(gi_path)
created = False


def restore_gitignore():
    """put .gitignore back as it was before this run (removed again when this run created it)."""
    if gi_before is None:
        return
    try:
        if gi_existed:
            with open(gi_path, "wb") as fh:
                fh.write(gi_before)
        else:
            os.remove(gi_path)
    except Exception:
        pass

if dev_file is not None:
    if coverage == "absent":
        # kept as bytes: the project's own lines are never re-encoded; a new line takes the file's line ending
        gi_before = open(gi_path, "rb").read() if gi_existed else b""
        eol = b"\r\n" if b"\r\n" in gi_before else b"\n"
        gl = gi_before.split(b"\n")
        entry = ("/" + dev_file).encode("utf-8")
        bare = [l.rstrip(b"\r") for l in gl]
        if b"# CRAFT dev access" in bare:
            gl.insert(bare.index(b"# CRAFT dev access") + 1, entry + eol[:-1])
            new = b"\n".join(gl)
        else:
            new = gi_before + (b"" if gi_before.endswith(b"\n") or not gi_before else eol) + \
                (eol if gi_before.strip() else b"") + b"# CRAFT dev access" + eol + entry + eol
        try:
            with open(gi_path, "wb") as fh:
                fh.write(new)
        except Exception:
            die(6, "gitignore_write_failed")
        if classify() != "covered":
            restore_gitignore()
            die(6, "post_write_uncovered:" + dev_file)
    if not exists:
        try:
            fd = os.open(full, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(header + "\n")
            created = True
        except Exception:
            restore_gitignore()
            die(6, "dev_file_create_failed:" + dev_file)

for key, _ in SECTIONS:
    if key in blocks:
        insert(key, blocks[key])
new_text = nl.join(lines) + nl
tmp = None
try:
    st = os.stat(rules)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(rules), prefix=".rules.md.")
    with os.fdopen(fd, "wb") as fh:
        fh.write(new_text.encode("utf-8"))
    os.chmod(tmp, st.st_mode & 0o7777)
    os.replace(tmp, rules)
except Exception:
    for leftover in ([tmp] if tmp else []) + ([full] if created else []):
        try:
            os.remove(leftover)
        except Exception:
            pass
    restore_gitignore()
    die(6, "rules_write_failed")

for key, _ in SECTIONS:
    out("SECTION=%s RESULT=%s" % (key, "written" if key in blocks else "untouched"))
if patterns:
    defaults = set(guard_defaults("SECRET"))
    for p in patterns:
        if p in defaults:
            out("PATTERN=%s DEFAULT=yes" % p)
if dev_file is not None:
    out("DEV_FILE=%s RESULT=%s" % (dev_file, "created" if created else "exists"))
    out("GITIGNORE=" + ("added" if gi_before is not None else "covered"))
    out("HEADER=" + header)
    event = {"hook_event_name": "PreToolUse", "tool_name": "Read", "session_id": "craft-secrets-setup",
             "tool_input": {"file_path": full}, "cwd": project}
    decision, reason = "error", ""
    try:
        r = subprocess.run(["bash", GUARD], input=json.dumps(event).encode(), capture_output=True, timeout=20,
                           env=dict(os.environ, CLAUDE_PROJECT_DIR=project))
        o = r.stdout.decode("utf-8", "replace").strip()
        if r.returncode == 0 and not o:
            decision = "allow"
        elif o:
            hs = json.loads(o).get("hookSpecificOutput", {})
            decision = hs.get("permissionDecision", "error")
            reason = hs.get("permissionDecisionReason", "")
    except Exception:
        decision = "error"
    out("GUARD=" + decision)
    if created and reason:
        out("REASON=" + " ".join(reason.split()))
sys.exit(0)
PY
