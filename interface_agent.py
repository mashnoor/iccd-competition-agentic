"""
Interface Extraction Agent - Provides Verilog module and port metadata.

This agent analyzes the RTL source and returns a structured summary of
module interfaces so the coordinator can enforce the correct I/O usage.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Dict, List, Optional


@dataclass
class PortInfo:
    direction: Optional[str] = None
    width: Optional[str] = None
    qualifiers: Optional[str] = None

    def format(self, name: str) -> str:
        direction = self.direction or "unknown"
        width = self.width or "1-bit implicit"
        qualifiers = f" ({self.qualifiers})" if self.qualifiers else ""
        return f"{direction} {width} {name}{qualifiers}"


class InterfaceAgent:
    """Extracts module interfaces without relying on the LLM client."""

    def __init__(self, llm_client):
        self.llm = llm_client  # Present for interface consistency
        self.name = "InterfaceAgent"

    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        modules = self._parse_modules(self._strip_comments(rtl_code))
        if not modules:
            return (
                "AUTO-EXTRACTED MODULE INTERFACES:\n"
                "No module definitions were detected. Preserve the existing interface manually."
            )

        lines: List[str] = [
            "AUTO-EXTRACTED MODULE INTERFACES:",
            "Use only these module and port names in the optimized design.",
        ]
        for module in modules:
            lines.append(f"\nModule `{module['name']}` interface:")
            ports = module["ports"]
            ordered_names = module["ordered"]
            if not ordered_names:
                lines.append("  - No ports detected.")
                continue
            for port_name in ordered_names:
                info = ports[port_name]
                lines.append(f"  - {info.format(port_name)}")

        lines.append(
            "\nSTRICT REQUIREMENTS:\n"
            "- Do not add, remove, or rename ports.\n"
            "- Maintain the module names exactly as listed.\n"
            "- Internal logic may change, but interfaces must remain identical."
        )
        return "\n".join(lines)

    def _strip_comments(self, code: str) -> str:
        """Remove Verilog // and /* */ comments for simpler parsing."""
        code = re.sub(r"/\*.*?\*/", "", code, flags=re.DOTALL)
        code = re.sub(r"//.*", "", code)
        return code

    def _parse_modules(self, code: str) -> List[Dict[str, object]]:
        module_pattern = re.compile(
            r"module\s+(?P<name>\w+)"
            r"(?:\s*#\s*\((?:[^()]*|\([^)]*\))*\))?"  # parameter block
            r"\s*\((?P<ports>.*?)\)\s*;"
            r"(?P<body>.*?)(?=endmodule\b)",
            re.DOTALL | re.IGNORECASE,
        )
        modules: List[Dict[str, object]] = []
        for match in module_pattern.finditer(code):
            module_name = match.group("name")
            ports_block = match.group("ports") or ""
            body_block = match.group("body") or ""
            port_data, ordered = self._collect_port_info(ports_block, body_block)
            modules.append({"name": module_name, "ports": port_data, "ordered": ordered})
        return modules

    def _collect_port_info(self, ports_block: str, body_block: str):
        port_data: Dict[str, PortInfo] = {}
        ordered: List[str] = []

        for entry in self._split_ports_block(ports_block):
            if not entry:
                continue
            direction = self._extract_direction(entry)
            width = self._extract_width(entry)
            qualifiers = self._extract_qualifiers(entry)
            names = self._extract_names(entry)
            for name in names:
                info = port_data.setdefault(name, PortInfo())
                if direction and not info.direction:
                    info.direction = direction
                if width and not info.width:
                    info.width = width
                if qualifiers and not info.qualifiers:
                    info.qualifiers = qualifiers
                if name not in ordered:
                    ordered.append(name)

        for decl_direction, decl_width, decl_qualifiers, decl_names in self._scan_body_for_ports(body_block):
            for name in decl_names:
                info = port_data.setdefault(name, PortInfo())
                if decl_direction:
                    info.direction = decl_direction
                if decl_width and not info.width:
                    info.width = decl_width
                if decl_qualifiers and not info.qualifiers:
                    info.qualifiers = decl_qualifiers
                if name not in ordered:
                    ordered.append(name)
        return port_data, ordered

    def _split_ports_block(self, block: str) -> List[str]:
        tokens: List[str] = []
        current: List[str] = []
        depth = 0
        for char in block:
            if char == "(":
                depth += 1
            elif char == ")":
                depth = max(depth - 1, 0)
            if char == "," and depth == 0:
                token = "".join(current).strip()
                if token:
                    tokens.append(token)
                current = []
                continue
            current.append(char)
        last = "".join(current).strip()
        if last:
            tokens.append(last)
        return tokens

    def _extract_direction(self, text: str) -> Optional[str]:
        match = re.search(r"\b(input|output|inout)\b", text)
        return match.group(1).lower() if match else None

    def _extract_width(self, text: str) -> Optional[str]:
        match = re.search(r"\[[^\]]+\]", text)
        return match.group(0).strip() if match else None

    def _extract_qualifiers(self, text: str) -> Optional[str]:
        qualifiers = re.findall(r"\b(reg|wire|logic|tri|signed|unsigned)\b", text)
        cleaned = " ".join(dict.fromkeys(qualifiers))  # preserve order, deduplicate
        return cleaned or None

    def _extract_names(self, text: str) -> List[str]:
        cleaned = re.sub(r"\b(input|output|inout)\b", "", text)
        cleaned = re.sub(r"\b(reg|wire|logic|tri|signed|unsigned)\b", "", cleaned)
        cleaned = re.sub(r"\[[^\]]+\]", "", cleaned)
        cleaned = cleaned.split("=")[0]  # drop default assignments
        names = [name.strip() for name in cleaned.replace("\n", " ").split(",")]
        return [name for name in names if name]

    def _scan_body_for_ports(self, body: str):
        pattern = re.compile(
            r"\b(input|output|inout)\b([^;]*);",
            re.IGNORECASE | re.DOTALL,
        )
        for match in pattern.finditer(body):
            direction = match.group(1).lower()
            decl = match.group(2)
            width = self._extract_width(decl)
            qualifiers = self._extract_qualifiers(decl)
            names = self._extract_names(decl)
            yield direction, width, qualifiers, names


