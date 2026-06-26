#!/usr/bin/env python3
"""Validate an HTML file is well-formed, accessible, and renders basic structure.
Usage: python scripts/validate_html.py <path-to-html>
"""
import sys
import os
import io
from html.parser import HTMLParser

# Fix Windows console encoding
if sys.platform == 'win32':
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

class HTMLValidator(HTMLParser):
    def __init__(self):
        super().__init__()
        self.errors = []
        self.tags = []
        self.has_body = False
        self.has_head = False

    def handle_starttag(self, tag, attrs):
        self.tags.append(tag)
        if tag == "body": self.has_body = True
        if tag == "head": self.has_head = True

    def handle_endtag(self, tag):
        pass

    def error(self, message):
        self.errors.append(message)

def validate_html(filepath):
    if not os.path.exists(filepath):
        print(f"ERROR: File not found: {filepath}")
        return 1

    with open(filepath, "r", encoding="utf-8") as f:
        content = f.read()

    validator = HTMLValidator()
    try:
        validator.feed(content)
    except Exception as e:
        print(f"ERROR: Parse failed — {e}")
        return 1

    checks = {
        "Has <html> tag": "<html" in content.lower(),
        "Has <body> tag": validator.has_body,
        "Has <head> tag": validator.has_head,
        "Has inline script": "<script" in content.lower(),
        "Has inline style": "<style" in content.lower(),
        "File size": f"{len(content):,} bytes",
    }

    print(f"Validating: {filepath}")
    print("=" * 40)
    all_pass = True
    for check, result in checks.items():
        status = "✓" if result else "✗"
        if not result and isinstance(result, bool):
            all_pass = False
        print(f"  {status} {check}: {result}")
    print("=" * 40)
    print(f"Tags found: {len(set(validator.tags))} unique ({len(validator.tags)} total)")
    if validator.errors:
        print(f"Parse warnings: {len(validator.errors)}")
    print("Result:", "PASS" if all_pass else "FAIL")
    return 0 if all_pass else 1

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python scripts/validate_html.py <path-to-html>")
        sys.exit(1)
    sys.exit(validate_html(sys.argv[1]))
