"""Builds the Luarmor uploads: one self-contained file per script, nothing fetched from GitHub but the icon sheets.

    python3 tools/bundle.py [out_dir]          (default: dist/)

Each bundle embeds what its script downloads today (the UI lib; for Shindo also shindo/esp.lua, shindo/teleports.lua
and Auto Spin RELL) and wraps the code that runs every frame or on every hooked call in LPH_NO_VIRTUALIZE, so Luraph
leaves it out of its VM (see docs.luarmor.net, "Insane Optimization Tricks & LPH Macro Usage"). The loader
link the hub re-queues after a teleport comes from tools/bundle.json.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
HOME = os.path.dirname(SCRIPTS)
TESTS = os.path.join(HOME, "dg3b2352313124scjd3124sanhgcdsahncdas457hs1amgdcankjcj")
LIB = os.path.join(HOME, "gwanjkcdsjawbdnjascdas-ui-lib", "qustah-ui-lib", "dist", "qustah-ui-lib.lua")

FALLBACK = "loadstring([[ function LPH_NO_VIRTUALIZE(f) return f end; ]])();\n"

# ---------------------------------------------------------------- tokens


class Tok:
    __slots__ = ("kind", "text", "start", "end", "line")

    def __init__(self, kind, text, start, end, line):
        self.kind, self.text, self.start, self.end, self.line = kind, text, start, end, line


def tokenize(src):
    """Names, keywords and punctuation with their offsets; strings, numbers and comments are skipped as single tokens."""
    out, i, n, line = [], 0, len(src), 1
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c in " \t\r":
            i += 1
            continue
        start = i
        long = re.match(r"\[(=*)\[", src[i:i + 64]) if c == "[" else None
        if src.startswith("--", i):
            long = re.match(r"--\[(=*)\[", src[i:i + 64])
            if long:
                j = src.index("]" + long.group(1) + "]", i) + len(long.group(1)) + 2
            else:
                j = src.find("\n", i)
                j = n if j < 0 else j
            line += src.count("\n", i, j)
            i = j
            continue
        if long:
            j = src.index("]" + long.group(1) + "]", i) + len(long.group(1)) + 2
            out.append(Tok("str", "", start, j, line))
            line += src.count("\n", i, j)
            i = j
            continue
        if c in "\"'`":
            j = i + 1
            while src[j] != c:
                j += 2 if src[j] == "\\" else 1
            j += 1
            out.append(Tok("str", "", start, j, line))
            line += src.count("\n", i, j)
            i = j
            continue
        m = re.match(r"[A-Za-z_]\w*", src[i:i + 128])
        if m:
            out.append(Tok("name", m.group(0), start, i + len(m.group(0)), line))
            i += len(m.group(0))
            continue
        m = re.match(r"0[xX][0-9a-fA-F_]+|\d[\d_]*(\.\d*)?([eE][+-]?\d+)?|\.\d+([eE][+-]?\d+)?", src[i:i + 64])
        if m:
            i += len(m.group(0))
            continue
        three, two = src[i:i + 3], src[i:i + 2]
        width = 3 if three in ("...", "..=") else 2 if two in ("==", "~=", "<=", ">=", "..", "::", "//", "+=", "-=", "*=", "/=") else 1
        out.append(Tok("op", src[i:i + width], start, i + width, line))
        i += width
    return out


OPENS = {"function", "if", "do", "repeat"}
CLOSES = {"end", "until"}


def function_spans(toks):
    """Every `function` keyword token index -> the index of its closing `end`."""
    spans, stack = {}, []
    for k, t in enumerate(toks):
        if t.kind != "name":
            continue
        if t.text in OPENS:
            stack.append(k)
        elif t.text in CLOSES:
            opener = stack.pop()
            if toks[opener].text == "function":
                spans[opener] = k
    if stack:
        raise SyntaxError("unbalanced blocks at line %d" % toks[stack[-1]].line)
    return spans


# ---------------------------------------------------------------- LPH_NO_VIRTUALIZE

HOT = re.compile(r"\b(RenderStepped|Heartbeat|Stepped|BindToRenderStep|hookmetamethod)\b|newcclosure\(function\b")
NAMED = re.compile(r"(?:(?:RenderStepped|Heartbeat|Stepped)\s*(?::\s*[Cc]onnect\s*\(|,)\s*)([A-Za-z_]\w*)\s*\)")


def virtualize_off(src, label, extra=()):
    """Wraps the hot functions of src in LPH_NO_VIRTUALIZE: the anonymous function handed to a frame signal or a
    hook, a local function handed to a frame signal by name, the function around a getgc() scan, and the local
    functions named in extra (called on every hooked call). Nested matches keep only the outer wrap."""
    toks = tokenize(src)
    spans = function_spans(toks)
    by_line = {}
    for k, t in enumerate(toks):
        by_line.setdefault(t.line, []).append(k)
    lines = src.split("\n")
    line_start = [0]
    for text in lines:
        line_start.append(line_start[-1] + len(text) + 1)
    picks = {}                                                    # function token index -> "anon" | "named"

    def local_function_before(name, before):
        for k in range(before, 2, -1):
            t = toks[k]
            if t.kind == "name" and t.text == name and toks[k - 1].text == "function" and toks[k - 2].text == "local":
                return k - 1
        return None

    for number, text in enumerate(lines, 1):
        code = text.split("--", 1)[0] if not text.lstrip().startswith("--") else ""
        hot = HOT.search(code)
        if not hot:
            continue
        indexes = by_line.get(number, [])
        anon = next((k for k in indexes if toks[k].text == "function" and toks[k + 1].text == "("
                     and toks[k].start - line_start[number - 1] >= hot.start()), None)
        if anon is not None:
            picks[anon] = "anon"
            continue
        named = NAMED.search(code)
        if named and indexes:
            k = local_function_before(named.group(1), indexes[0])
            if k is None:
                print("  [%s] line %d: %s is not a local function here, left virtualized" % (label, number, named.group(1)))
            else:
                picks[k] = "named"
    for k, t in enumerate(toks):
        if t.text == "getgc" and toks[k + 1].text == "(":
            inner = max((f for f, e in spans.items() if f < k < e), default=None)
            if inner is None:
                continue
            if toks[inner - 1].text == "local":
                picks[inner] = "named"
            elif toks[inner + 1].text == "(":
                picks[inner] = "anon"
            else:
                print("  [%s] line %d: the getgc scan is in a named function, left virtualized" % (label, t.line))
    for pattern in extra:
        found = [k for k in range(len(toks) - 2) if toks[k].text == "local" and toks[k + 1].text == "function"
                 and toks[k + 2].text == pattern]
        if len(found) != 1:
            raise SystemExit("[%s] expected one local function %s, found %d" % (label, pattern, len(found)))
        picks[found[0] + 1] = "named"

    chosen = sorted(picks)
    outer = [k for k in chosen if not any(o < k and spans[k] <= spans[o] for o in chosen if o != k)]
    edits = []                                                    # (offset, remove, insert)
    for k in outer:
        if toks[k - 2].text == "LPH_NO_VIRTUALIZE":
            continue
        close = toks[spans[k]]
        if picks[k] == "anon":
            edits.append((toks[k].start, 0, "LPH_NO_VIRTUALIZE("))
        else:
            name = toks[k + 1].text
            local = toks[k - 1]
            edits.append((local.start, toks[k + 1].end - local.start, "local %s; %s = LPH_NO_VIRTUALIZE(function" % (name, name)))
        edits.append((close.end, 0, ")"))
    for offset, remove, insert in sorted(edits, key=lambda e: e[0], reverse=True):
        src = src[:offset] + insert + src[offset + remove:]
    print("  [%s] %d functions left out of the VM" % (label, len(outer)))
    return src


# ---------------------------------------------------------------- assembly


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def replace_once(src, old, new, label):
    count = src.count(old)
    if count != 1:
        raise SystemExit("[%s] expected the text once, found it %d times:\n%s" % (label, count, old[:200]))
    return src.replace(old, new)


def replace_region(src, start, stop, new, label):
    a = src.find(start)
    b = src.find(stop, a)
    if a < 0 or b < 0 or src.count(start) != 1:
        raise SystemExit("[%s] region %r .. %r not found once" % (label, start[:40], stop[:40]))
    return src[:a] + new + src[b + len(stop):]


def embedded(source):
    """A chunk's source as an expression that runs it and gives its result."""
    return "(function(...)\n" + source.rstrip() + "\nend)()"


def stats_module(local_config):
    """tools/stats.lua with the Worker address and log token filled in, as an expression; None without a config."""
    stats = local_config.get("stats") or {}
    url, token = stats.get("url", ""), stats.get("token", "")
    if not url or not token:
        return None
    if not re.fullmatch(r"https://[\w./-]+", url) or not re.fullmatch(r"[\w-]{16,}", token):
        raise SystemExit("[stats] bundle.local.json: url must be a plain https link, token 16+ letters/digits/-/_")
    module = read(os.path.join(HERE, "stats.lua")).replace("@@URL@@", url).replace("@@TOKEN@@", token)
    return embedded(module)


def header(src):
    first, rest = src.split("\n", 1)
    return first + "\n" + FALLBACK + rest


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(SCRIPTS, "dist")
    os.makedirs(out, exist_ok=True)
    links = json.loads(read(os.path.join(HERE, "bundle.json")))
    # the stats address and token never go to GitHub: they live in the git-ignored tools/bundle.local.json
    local_path = os.path.join(HERE, "bundle.local.json")
    stats = stats_module(json.loads(read(local_path)) if os.path.exists(local_path) else {})
    lib = virtualize_off(read(LIB), "lib")

    # Auto Spin RELL rides inside the Shindo bundle as source text: the hub runs it with loadstring and hands the
    # text over in env.QustahRELLSource, and RELL queues that text for the rejoin after each rollback (a queued
    # script runs alone, so RELL keeps no LPH_NO_VIRTUALIZE of its own)
    rell = read(os.path.join(TESTS, "rellauto"))
    rell = replace_region(rell, "-- the raw link of this script", '@main/rellauto"\n',
                          "-- queued again before every rollback (its text, from env.QustahRELLSource), so it starts again by itself\n"
                          "-- after the rejoin (no autoexec needed)\n", "rellauto")
    rell = replace_once(rell, "if queue and not stopped and not env.RELL_NOQUEUE then",
                        "if queue and not stopped and not env.RELL_NOQUEUE and type(env.QustahRELLSource) == \"string\" then", "rellauto")
    rell = replace_region(rell, ".. \"local function get(url)", "or get('\" .. mirrorUrl .. \"'))()\")",
                          ".. \"local source = \" .. string.format(\"%q\", env.QustahRELLSource) .. \"\\n\"\n"
                          "\t\t\t\t\t.. \"local env = (getgenv and getgenv()) or _G env.QustahRELLSource = source loadstring(source)()\")",
                          "rellauto")
    if "scriptUrl" in rell or "mirrorUrl" in rell:
        raise SystemExit("[rellauto] still uses its raw link")
    level = next(n for n in range(1, 10) if "]" + "=" * n + "]" not in rell)

    shindo = read(os.path.join(SCRIPTS, "QustahShindo.lua"))
    shindo = re.sub(r'local rawLink =\s*"[^"]+"', 'local rawLink = "%s"' % links["loader"], shindo, count=1)
    shindo = replace_once(shindo, "local src = fetch(rellLink)",
                          "env.QustahRELLSource = rellSource\n\t\tlocal src = rellSource", "shindo")
    shindo = replace_once(shindo, '"Couldn\'t download the script (raw GitHub and jsDelivr)"', '"Couldn\'t start the script"', "shindo")
    shindo = virtualize_off(shindo, "QustahShindo", extra=("redirect", "handler"))
    shindo = re.sub(r'local rellLink =\s*"[^"]+"',
                    lambda _: "local rellSource = [%s[\n%s]%s]" % ("=" * level, rell, "=" * level), shindo, count=1)
    shindo = replace_region(shindo, "local source, problems = fetch(\n",
                            "Lib = chunk()", "Lib = " + embedded(lib), "shindo")
    files = {name: virtualize_off(read(os.path.join(TESTS, "shindo", name)), name) for name in ("esp.lua", "teleports.lua")}
    table = "local shindoChunks = {\n" + "".join(
        '    ["%s"] = function(...)\n%s\nend,\n' % (name, body.rstrip()) for name, body in files.items()) + "}\n"
    shindo = replace_once(shindo, "local fileErrors = {}\n", table + "local fileErrors = {}\n", "shindo")
    shindo = replace_region(shindo, "local source, problems = fetch(shindoFiles .. name)",
                            "if not chunk then error(err, 0) end", "local chunk = shindoChunks[name]", "shindo")
    shindo = re.sub(r'local shindoFiles =\s*"[^"]+"\n', "", shindo, count=1)

    bundles = {"QustahShindo.lua": shindo}
    # Minigames carries Target Assist (run in its place): both load the lib, so both copies of that block are swapped
    for name in ("QustahMinigames.lua",):
        src = virtualize_off(read(os.path.join(SCRIPTS, name)), name)
        swapped = 0
        while "local libSources = {" in src:
            start = src.index("local libSources = {")
            stop = src.index("local Lib = loadLib()", start) + len("local Lib = loadLib()")
            src = src[:start] + "local Lib = bundledLib" + src[stop:]
            swapped += 1
        if swapped != 2:
            raise SystemExit("[%s] lib blocks: %d, expected 2 (Minigames nd Target Assist)" % (name, swapped))
        first, rest = src.split("\n", 1)  # (one copy for both, under da title line)
        bundles[name] = first + "\nlocal bundledLib = " + embedded(lib) + "\n" + rest

    for name, src in bundles.items():
        pattern = r"^(local startStats|hub\.StartStats) = nil -- .*$"
        marker = re.search(pattern, src, re.M)
        if not marker or len(re.findall(pattern, src, re.M)) != 1:
            raise SystemExit("[%s] the stats line is missing" % name)
        if stats:
            src = src[:marker.start()] + marker.group(1) + " = " + stats + src[marker.end():]
            bundles[name] = src
        if "raw.githubusercontent.com/79650/gwanjkcdsjawbdnjascdas-ui-lib/refs/heads/main/qustah-ui-lib/dist" in src:
            raise SystemExit("[%s] still downloads the lib" % name)
        with open(os.path.join(out, name), "w", encoding="utf-8") as f:
            f.write(header(src))
        print("%s: %d lines%s" % (name, src.count("\n") + 2, "" if stats else " (no stats: tools/bundle.local.json missing)"))


if __name__ == "__main__":
    main()
