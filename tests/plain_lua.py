"""Rewrite Windower's syntax extensions as standard Lua, in place.

'text':method() becomes ('text'):method(), and function() ... end() becomes (function() ... end)().
"""
import re
import sys

TOKEN = re.compile(
    r"--\[(=*)\[.*?\]\1\]|--[^\n]*|\[(=*)\[.*?\]\2\]|'(?:\\.|[^'\\])*'|\"(?:\\.|[^\"\\])*\""
    r"|\s+|[A-Za-z_]\w*|\d[\w.]*|.", re.S)


def wrap_called_functions(source):
    lines = source.split('\n')
    for end, line in enumerate(lines):
        match = re.match(r'([ \t]*)end\(', line)
        if not match:
            continue
        indent = match.group(1)
        for start in range(end - 1, -1, -1):
            if re.match(indent + r'\S', lines[start]):
                if 'function(' in lines[start]:
                    lines[start] = lines[start].replace('function(', '(function(', 1)
                    lines[end] = indent + 'end)(' + line[match.end():]
                break
    return '\n'.join(lines)


def convert(source):
    source = wrap_called_functions(source)
    out, braces, closed = [], [], None
    for match in TOKEN.finditer(source):
        token = match.group()
        if token.isspace() or token.startswith('--'):
            out.append(token)
            continue
        if token == ':' and out:
            last = out[-1]
            start = None
            if last[0] in '\'"' or last in ('true', 'false') or last[0].isdigit():
                start = len(out) - 1
            elif last == '}':
                start = closed
            if start is not None:
                before = next((t for t in reversed(out[:start]) if not t.isspace()), '')
                call = re.match(r'[\w)\]]', before[-1:]) and before not in ('return', 'and', 'or', 'not', 'in', 'then', 'do', 'else')
                if not call:
                    out[start] = '(' + out[start]
                    out[-1] += ')'
        if token == '{':
            braces.append(len(out))
        elif token == '}':
            closed = braces.pop()
        out.append(token)
    return ''.join(out)


for path in sys.argv[1:]:
    with open(path, encoding='utf-8', errors='surrogateescape', newline='') as file:
        text = file.read()
    with open(path, 'w', encoding='utf-8', errors='surrogateescape', newline='') as file:
        file.write(convert(text))
