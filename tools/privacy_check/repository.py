"""Reads everything that a push could publish."""

import subprocess
from pathlib import Path


class Repository:
    def __init__(self, root):
        self._root = Path(root)

    def texts(self):
        """Yields (location, text) pairs."""
        yield from self._working_files()
        yield from self._commits()
        yield from self._history_files()

    def _git(self, *args, stdin=None):
        command = ["git", "-c", f"safe.directory={self._root.as_posix()}", "-C", str(self._root)]
        return subprocess.run(
            [*command, *args], input=stdin, capture_output=True, check=True
        ).stdout

    def _working_files(self):
        listing = self._git("ls-files", "-z", "--cached", "--others", "--exclude-standard")
        for name in filter(None, self._decode(listing).split("\0")):
            path = self._root / name
            if path.is_file():
                yield name, f"{name}\n{self._decode(path.read_bytes())}"

    def _commits(self):
        log = self._git("log", "--all", "--format=%H%x00%an <%ae>%n%cn <%ce>%n%B%x00")
        fields = self._decode(log).split("\0")
        for commit, text in zip(fields[::2], fields[1::2]):
            yield f"commit {commit.strip()[:10]}", text

    def _history_files(self):
        listing = self._decode(self._git("rev-list", "--objects", "--all"))
        paths = dict(line.split(" ", 1) for line in listing.splitlines() if " " in line)
        if not paths:
            return
        output = self._git("cat-file", "--batch", stdin="\n".join(paths).encode() + b"\n")
        position = 0
        for object_id, path in paths.items():
            header_end = output.index(b"\n", position)
            _, kind, size = output[position:header_end].split()
            start = header_end + 1
            end = start + int(size)
            position = end + 1
            content = self._decode(output[start:end]) if kind == b"blob" else ""
            yield f"history of {path}", f"{path}\n{content}"

    @staticmethod
    def _decode(data):
        return data.decode("utf-8", errors="replace")
