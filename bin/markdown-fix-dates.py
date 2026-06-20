#!/usr/bin/env python3
# markdown-fix-dates — scan markdown files and ensure date frontmatter matches filename date

from __future__ import annotations

import os
import re
import sys
from datetime import datetime
from pathlib import Path
from typing import NamedTuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _cli_ui as ui
from _cli_ui import C


class FileStatus(NamedTuple):
    path: Path
    has_date_in_filename: bool
    has_frontmatter: bool
    has_date_property: bool
    extracted_date: str | None


def usage(exit_code: int = 0) -> None:
    ui.say("Usage: markdown-fix-dates [path] [-y|--yes] [-d|--dry-run] [-h|--help]")
    ui.say("  path         Relative path to scan (default: current directory)")
    ui.say("  -y, --yes    skip confirmation prompt")
    ui.say("  -d, --dry-run only scan and report, do not patch")
    ui.say("  -h, --help   show this help")
    sys.exit(exit_code)


def parse_args() -> tuple[str, bool, bool]:
    args = sys.argv[1:]

    if "-h" in args or "--help" in args:
        usage(0)

    yes = False
    dry_run = False
    path = "."

    positional_args = []
    for arg in args:
        if arg in ("-y", "--yes"):
            yes = True
        elif arg in ("-d", "--dry-run"):
            dry_run = True
        elif arg.startswith("-"):
            ui.die(f"unknown option: {arg}\nTry 'markdown-fix-dates --help' for more information.")
        else:
            positional_args.append(arg)

    if len(positional_args) > 1:
        ui.die("too many arguments\nTry 'markdown-fix-dates --help' for more information.")
    elif len(positional_args) == 1:
        path = positional_args[0]

    return path, yes, dry_run


def extract_date_from_filename(filename: str) -> str | None:
    # Extract date from filename if it starts with YYYY-MM-DD pattern
    pattern = r"^(\d{4}-\d{2}-\d{2})"
    match = re.match(pattern, filename)
    if match:
        try:
            date_str = match.group(1)
            # Validate it's a real date
            datetime.strptime(date_str, "%Y-%m-%d")
            return date_str
        except ValueError:
            return None
    return None


def parse_frontmatter(content: str) -> tuple[dict | None, str]:
    # Parse Obsidian-style frontmatter from markdown content
    # Returns (frontmatter_dict, remaining_content) or (None, content) if no frontmatter
    if not content.startswith("---"):
        return None, content

    # Find the closing ---
    lines = content.split("\n")
    if len(lines) < 2:
        return None, content

    # Check if it's actually frontmatter (not just a horizontal rule)
    # Look for the closing --- on its own line
    end_idx = None
    for i, line in enumerate(lines[1:], start=1):
        if line.strip() == "---":
            end_idx = i
            break

    if end_idx is None:
        return None, content

    # Parse the frontmatter content
    frontmatter_lines = lines[1:end_idx]
    frontmatter = {}

    current_key = None
    current_value_lines = []

    for line in frontmatter_lines:
        # Check for key: value pattern
        match = re.match(r"^(\w+):\s*(.*)$", line)
        if match:
            # Save previous key if exists
            if current_key:
                frontmatter[current_key] = "\n".join(current_value_lines).strip()
            current_key = match.group(1)
            current_value_lines = [match.group(2)]
        elif current_key and line.strip().startswith("-"):
            # List item - append to current value
            current_value_lines.append(line.strip())
        elif current_key and line.strip() and not line.strip().startswith("#"):
            # Continuation of previous value (for multi-line strings)
            current_value_lines.append(line)
        elif line.strip() == "" and current_key:
            # Empty line - might be end of multi-line value
            current_value_lines.append(line)

    if current_key:
        frontmatter[current_key] = "\n".join(current_value_lines).strip()

    remaining_content = "\n".join(lines[end_idx + 1 :])
    return frontmatter, remaining_content


def check_file(file_path: Path) -> FileStatus:
    # Check a single markdown file for date in filename and frontmatter
    filename = file_path.name
    extracted_date = extract_date_from_filename(filename)
    has_date_in_filename = extracted_date is not None

    try:
        content = file_path.read_text(encoding="utf-8")
    except Exception as e:
        ui.say(f"{C.y}!{C.x} Warning: Could not read {file_path}: {e}")
        return FileStatus(
            path=file_path,
            has_date_in_filename=has_date_in_filename,
            has_frontmatter=False,
            has_date_property=False,
            extracted_date=extracted_date,
        )

    frontmatter, _ = parse_frontmatter(content)
    has_frontmatter = frontmatter is not None
    has_date_property = False

    if frontmatter and "date" in frontmatter:
        has_date_property = True

    return FileStatus(
        path=file_path,
        has_date_in_filename=has_date_in_filename,
        has_frontmatter=has_frontmatter,
        has_date_property=has_date_property,
        extracted_date=extracted_date,
    )


def scan_directory(directory: Path) -> list[FileStatus]:
    # Recursively scan directory for markdown files
    results = []

    for root, _, files in os.walk(directory):
        for filename in files:
            if filename.endswith(".md"):
                file_path = Path(root) / filename
                results.append(check_file(file_path))

    return results


def generate_report(results: list[FileStatus]) -> dict:
    # Generate report from scan results
    report = {
        "total_files": len(results),
        "correct_files": [],
        "no_date_in_filename": [],
        "missing_frontmatter": [],
        "missing_date_property": [],
    }

    for status in results:
        if not status.has_date_in_filename:
            report["no_date_in_filename"].append(status)
        elif status.has_frontmatter and status.has_date_property:
            report["correct_files"].append(status)
        elif not status.has_frontmatter:
            report["missing_frontmatter"].append(status)
        elif not status.has_date_property:
            report["missing_date_property"].append(status)

    return report


def print_report(report: dict) -> None:
    # Print the scan report
    ui.say("\n" + "=" * 60)
    ui.say(f"{C.b}MARKDOWN DATE SCAN REPORT{C.x}")
    ui.say("=" * 60)

    ui.say(f"\nTotal markdown files scanned: {report['total_files']}")

    ui.say(f"\n{C.g}✓{C.x} Correct files (date in filename + frontmatter with date): {len(report['correct_files'])}")
    if report["correct_files"]:
        for status in report["correct_files"]:
            ui.say(f"    - {status.path}")

    ui.say(f"\n{C.d}○{C.x} Files without date in filename: {len(report['no_date_in_filename'])}")
    if report["no_date_in_filename"]:
        for status in report["no_date_in_filename"]:
            ui.say(f"    - {status.path}")

    ui.say(f"\n{C.r}✗{C.x} Files missing frontmatter entirely: {len(report['missing_frontmatter'])}")
    if report["missing_frontmatter"]:
        for status in report["missing_frontmatter"]:
            ui.say(f"    - {status.path}")
            ui.say(f"      (date in filename: {status.extracted_date})")

    ui.say(f"\n{C.y}⚠{C.x} Files with frontmatter but missing date property: {len(report['missing_date_property'])}")
    if report["missing_date_property"]:
        for status in report["missing_date_property"]:
            ui.say(f"    - {status.path}")
            ui.say(f"      (date in filename: {status.extracted_date})")

    ui.say("\n" + "=" * 60)


def patch_file(status: FileStatus) -> bool:
    # Patch a file to add/update frontmatter with date property
    try:
        content = status.path.read_text(encoding="utf-8")
    except Exception as e:
        ui.say(f"{C.r}✗{C.x} Error reading {status.path}: {e}")
        return False

    frontmatter, remaining_content = parse_frontmatter(content)

    if frontmatter is None:
        # No frontmatter - create new one
        new_frontmatter = f"---\ndate: {status.extracted_date}\n---\n\n"
        new_content = new_frontmatter + content.lstrip()
    else:
        # Has frontmatter - add/update date property
        frontmatter["date"] = status.extracted_date

        # Reconstruct frontmatter
        fm_lines = ["---"]
        for key, value in frontmatter.items():
            if "\n" in value or value.startswith("-"):
                # Multi-line value or list
                fm_lines.append(f"{key}:")
                for line in value.split("\n"):
                    fm_lines.append(f"  {line}")
            else:
                fm_lines.append(f"{key}: {value}")
        fm_lines.append("---")

        new_content = "\n".join(fm_lines) + "\n" + remaining_content

    try:
        status.path.write_text(new_content, encoding="utf-8")
        return True
    except Exception as e:
        ui.say(f"{C.r}✗{C.x} Error writing {status.path}: {e}")
        return False


def confirm(prompt: str = "Proceed?") -> bool:
    # Prompt for confirmation (Y/n)
    if not sys.stdin.isatty():
        return True
    try:
        sys.stderr.write(f"{C.y}?{C.x} {prompt} [Y/n] ")
        sys.stderr.flush()
        with open("/dev/tty", "r") as tty:
            ans = tty.readline().strip()
        return not ans.lower().startswith("n")
    except Exception:
        try:
            ans = input().strip()
            return not ans.lower().startswith("n")
        except (KeyboardInterrupt, EOFError):
            return False


def confirm_and_patch(report: dict, auto_confirm: bool = False) -> None:
    # Ask user for confirmation and patch files
    files_to_patch = report["missing_frontmatter"] + report["missing_date_property"]

    if not files_to_patch:
        ui.say("\nNo files need patching. All good!")
        return

    ui.say(f"\n{'=' * 60}")
    ui.say(f"{C.b}READY TO PATCH {len(files_to_patch)} FILES{C.x}")
    ui.say("=" * 60)

    for status in files_to_patch:
        action = "Add frontmatter with" if not status.has_frontmatter else "Add date property to existing frontmatter for"
        ui.say(f"  - {action}: {status.path}")
        ui.say(f"    (date: {status.extracted_date})")

    if auto_confirm:
        proceed = True
    else:
        ui.say("\n" + "=" * 60)
        proceed = confirm("Do you want to proceed with patching?")

    if proceed:
        ui.say("\nPatching files...")
        success_count = 0
        fail_count = 0

        for status in files_to_patch:
            if patch_file(status):
                ui.ok(f"Patched: {status.path}")
                success_count += 1
            else:
                ui.say(f"  {C.r}✗{C.x} Failed: {status.path}")
                fail_count += 1

        ui.say(f"\nDone! {success_count} files patched successfully, {fail_count} failures.")
    else:
        ui.say(f"\n{C.d}−{C.x} Patching cancelled by user.")


def main() -> int:
    path_str, yes, dry_run = parse_args()

    target_path = Path(path_str).resolve()

    if not target_path.exists():
        ui.die(f"Path '{path_str}' does not exist.")

    if not target_path.is_dir():
        ui.die(f"Path '{path_str}' is not a directory.")

    ui.say(f"Scanning markdown files in: {target_path}")

    with ui.spin("scanning markdown files"):
        results = scan_directory(target_path)

    report = generate_report(results)
    print_report(report)

    if dry_run:
        ui.say(f"\n{C.d}−{C.x} (Dry run mode - no files were modified)")
        return 0

    confirm_and_patch(report, auto_confirm=yes)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
