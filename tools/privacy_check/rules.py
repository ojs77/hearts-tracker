"""What counts as private. A rule reports a kind of problem, never the value."""

import re


class SecretRule:
    PATTERNS = [
        re.compile(pattern)
        for pattern in (
            r"AKIA[0-9A-Z]{16}",
            r"gh[pousr]_[A-Za-z0-9]{36,}",
            r"github_pat_[A-Za-z0-9_]{22,}",
            r"AIza[0-9A-Za-z_-]{35}",
            r"GOCSPX-[0-9A-Za-z_-]{20,}",
            r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
            r"(?i)(?:api[_-]?token|client[_-]?secret|password)[\"']?\s*[:=]\s*[\"'][A-Za-z0-9_\-]{20,}[\"']",
        )
    ]

    def problems(self, text):
        if any(pattern.search(text) for pattern in self.PATTERNS):
            yield "secret or key"


class EmailRule:
    ADDRESS = re.compile(r"[A-Za-z0-9._%+-]+@((?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,})")
    PLACEHOLDER_DOMAINS = ("invalid", "example", "example.com", "users.noreply.github.com")

    def problems(self, text):
        if any(not self._is_placeholder(match) for match in self.ADDRESS.finditer(text)):
            yield "email address"

    def _is_placeholder(self, match):
        domain = match.group(1).lower()
        if match.group(0).lower() in ("git@github.com", "noreply@github.com"):
            return True
        return any(domain == d or domain.endswith("." + d) for d in self.PLACEHOLDER_DOMAINS)


class NameRule:
    """Whole-word match against a list that is kept outside the repository."""

    def __init__(self, names):
        self._patterns = [
            re.compile(rf"(?<![^\W_]){re.escape(name)}(?![^\W_])", re.IGNORECASE)
            for name in names
        ]

    def problems(self, text):
        if any(pattern.search(text) for pattern in self._patterns):
            yield "blocked name"
