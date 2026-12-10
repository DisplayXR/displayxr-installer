#!/usr/bin/env python3
"""Fail when a command string in the bundle's .nsi gets near NSIS_MAX_STRLEN.

The stock makensis CI uses (NSIS 3.x from SourceForge / choco, not the
"large strings" build) holds a string in 1024 chars including the
terminator. A longer command is cut short at run time without any warning:
bundle v2.9.57's inlined `powershell -Command "..."` catalog query for the
Leia conversion runtime grew to 1030 chars after variable expansion, PowerShell
got a truncated script ("Missing ]" at char 902), and the decision never ran.

A literal is checked when it is the command of an exec instruction (nsExec::*,
ExecDos::*, ExecWait, Exec, ExecShell*) or mentions -Command / powershell
anywhere. Variables expand at run time (an install path, $PLUGINSDIR, the
PowerShell path), so the limit on the source literal is LIMIT, well under 1023.
Anything longer belongs in a .ps1 extracted to $PLUGINSDIR and run with -File.

Usage: check_nsis_exec_strings.py [file.nsi ...]   (default: installer/**/*.nsi)
"""
import glob
import os
import re
import sys

LIMIT = 900
EXEC = re.compile(r'^\s*(nsExec::\w+|ExecDos::\w+|ExecWait|Exec|ExecShell\w*)\b', re.I)
INTEREST = re.compile(r'-command\b|-encodedcommand\b|powershell', re.I)


def logical_lines(path):
    """NSIS lines, with trailing-backslash continuations joined."""
    buf, start = '', None
    with open(path, encoding='utf-8', errors='replace') as f:
        for n, raw in enumerate(f, 1):
            line = raw.rstrip('\r\n')
            if start is None:
                start = n
            if line.endswith('\\') and not line.endswith('$\\'):
                buf += line[:-1]
                continue
            yield start, buf + line
            buf, start = '', None
    if buf:
        yield start, buf


def literals(line):
    """Quoted NSIS strings ("...", '...', `...`); $\\x is an escape inside them."""
    out, i = [], 0
    while i < len(line):
        c = line[i]
        if c in ';#' :
            break  # comment
        if c in '"\'`':
            j = i + 1
            while j < len(line) and line[j] != c:
                j += 3 if line.startswith('$\\', j) else 1
            out.append(line[i + 1:j])
            i = j + 1
            continue
        i += 1
    return out


def main(argv):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    files = argv or sorted(glob.glob(os.path.join(root, 'installer', '**', '*.nsi'), recursive=True))
    bad = 0
    for path in files:
        for n, line in logical_lines(path):
            lits = literals(line)
            if not lits:
                continue
            is_exec = bool(EXEC.match(line))
            for k, lit in enumerate(lits):
                if not ((is_exec and k == 0) or INTEREST.search(lit)):
                    continue
                size = len(lit.replace('$$', '$'))
                if size > LIMIT:
                    print(f'::error file={os.path.relpath(path, root)},line={n}::'
                          f'command string is {size} chars (limit {LIMIT}; NSIS cuts every '
                          f'string at 1023 after variables expand). Move it into a .ps1 '
                          f'extracted to $PLUGINSDIR and run it with -File.')
                    bad += 1
    if bad:
        return 1
    print(f'OK: no exec / PowerShell command string in {len(files)} .nsi file(s) is over {LIMIT} chars.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
