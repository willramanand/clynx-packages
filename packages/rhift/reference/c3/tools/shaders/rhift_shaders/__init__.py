"""rhift-shaders: offline shader toolchain for Rhift and its consumers (RQ-13).

Build-time only, never shipped. Python 3 stdlib only; run with `python -I`.
Design: docs/architecture/rq13-shader-tool.md. Fetch hardening ported from Ptah R1.1
(`ptah:tools/fetch-shader-tools.py`, same author, Apache-2.0).
"""


class ToolchainError(Exception):
    """Any pin, fetch or verification failure. Callers treat it as a red build."""


class ShaderError(ToolchainError):
    """Manifest, compile, validation or lock failure (RQ-13 S2). A red build."""
