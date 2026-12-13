#!/usr/bin/env python3
"""Fail if any tracked .nix file embeds multi-line inline files or scripts."""

from pathlib import Path
import re
import sys

INLINE_PATTERNS = (
    re.compile(r"\bwriteText(?:File)?\b"),
    re.compile(r"\bwriteShell(?:Script|ScriptBin|Application)\b"),
    re.compile(r"\btext\s*=\s*''"),
)

MULTILINE_HEREDOC = re.compile(r"''(.*?)''", re.DOTALL)


def check_file(path: Path) -> list[str]:
    content = path.read_text(encoding="utf-8")
    violations: list[str] = []
    for match in MULTILINE_HEREDOC.finditer(content):
        body = match.group(1)
        if body.count("\n") < 4:
            continue
        start_line = content.count("\n", 0, match.start()) + 1
        context_start = max(0, match.start() - 200)
        preceding = content[context_start : match.start()]
        if any(pattern.search(preceding) for pattern in INLINE_PATTERNS):
            violations.append(
                f"{path}:{start_line}: multi-line inline file in Nix expression"
            )
    return violations


def main(argv: list[str]) -> int:
    root = Path(argv[1]) if len(argv) > 1 else Path(".")
    nix_files = sorted(root.rglob("*.nix"))
    violations = [
        issue for nix_file in nix_files for issue in check_file(nix_file)
    ]
    if violations:
        for issue in violations:
            print(issue, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
