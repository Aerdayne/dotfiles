import argparse
import json
import os
import re
import shutil
import sys
import tempfile
import tomllib

HEADER = re.compile(r"^\s*\[\[?\s*([^\]]+?)\s*\]\]?\s*(#.*)?$")


def render(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return "[" + ", ".join(render(v) for v in value) + "]"
    raise SystemExit(f"unsupported value in base config: {value!r}")


def managed_keys(base):
    for key, value in base.items():
        if isinstance(value, dict):
            for sub, subvalue in value.items():
                if isinstance(subvalue, dict):
                    raise SystemExit(f"nested table [{key}.{sub}] isn't supported in the base config")
                yield key, sub, subvalue
        else:
            yield "", key, value


def bracket_depth(text):
    depth, quote = 0, None
    for i, character in enumerate(text):
        if quote:
            if character == quote and text[i - 1] != "\\":
                quote = None
        elif character in "\"'":
            quote = character
        elif character == "#":
            break
        elif character == "[":
            depth += 1
        elif character == "]":
            depth -= 1
    return depth


def section_range(lines, table):
    if table == "":
        start = 0
    else:
        start = next((i + 1 for i, line in enumerate(lines)
                      if (m := HEADER.match(line)) and m.group(1) == table and not line.lstrip().startswith("[[")), None)
        if start is None:
            return None
    end = next((i for i in range(start, len(lines)) if HEADER.match(lines[i])), len(lines))
    return start, end


def set_key(lines, table, key, line):
    bounds = section_range(lines, table)
    name = f"{table}.{key}" if table else key
    if bounds is None:
        lines += ["", f"[{table}]", line]
        return f"added [{table}] with {key}"
    start, end = bounds
    pattern = re.compile(rf"^\s*{re.escape(key)}\s*=")
    for i in range(start, end):
        if pattern.match(lines[i]):
            j, depth = i, bracket_depth(lines[i].split("=", 1)[1])
            while depth > 0 and j + 1 < end:
                j += 1
                depth += bracket_depth(lines[j])
            if lines[i:j + 1] == [line]:
                return None
            lines[i:j + 1] = [line]
            return f"set {name}"
    insert_at = end
    while insert_at > start and lines[insert_at - 1].strip() == "":
        insert_at -= 1
    lines.insert(insert_at, line)
    return f"added {name}"


def main():
    parser = argparse.ArgumentParser(description="Write the base settings into Codex's live config.")
    parser.add_argument("--dry-run", action="store_true", help="print the changes without writing")
    parser.add_argument("--target", default=os.path.expanduser("~/.codex/config.toml"))
    args = parser.parse_args()

    base_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.toml")
    with open(base_path, "rb") as f:
        base = tomllib.load(f)

    if os.path.islink(args.target):
        raise SystemExit(f"{args.target} is a link; Codex needs a real file here")
    original = open(args.target).read() if os.path.exists(args.target) else ""
    lines = original.splitlines()

    changes = [c for table, key, value in managed_keys(base)
               if (c := set_key(lines, table, key, f"{key} = {render(value)}"))]
    if not changes:
        print(f"{args.target}: already matches the base settings")
        return

    result = "\n".join(lines).lstrip("\n") + "\n"
    parsed = tomllib.loads(result)
    for table, key, value in managed_keys(base):
        actual = parsed.get(table, {}).get(key) if table else parsed.get(key)
        if actual != value:
            raise SystemExit(f"stopped: {table + '.' if table else ''}{key} would be {actual!r}, not {value!r}")

    for change in changes:
        print(f"{args.target}: {change}")
    if args.dry_run:
        print("dry run: nothing written")
        return

    os.makedirs(os.path.dirname(args.target), exist_ok=True)
    backup = args.target + ".before-dotfiles"
    if original and not os.path.exists(backup):
        shutil.copy2(args.target, backup)
        print(f"Saved the previous file as {backup}")
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(args.target))
    with os.fdopen(fd, "w") as f:
        f.write(result)
    if original:
        shutil.copymode(args.target, tmp)
    os.replace(tmp, args.target)


if __name__ == "__main__":
    sys.exit(main())
