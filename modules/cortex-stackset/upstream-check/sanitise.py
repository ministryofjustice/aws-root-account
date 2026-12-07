#!/usr/bin/env python3
"""Sanitise a Cortex Cloud AWS onboarding template and compare it with the
committed reference.

Palo Alto generates the onboarding CloudFormation per tenant and sends it
privately; there is no public URL to watch (unlike Wiz). Run this on each new
template you receive:

    python3 -I -B upstream-check/sanitise.py NEW.yml            # compare only
    python3 -I -B upstream-check/sanitise.py NEW.yml --write    # update reference

It extracts the member-account template (the StackSet TemplateBody inside the
vendor file), replaces only identifiers with fixed placeholders, refuses to
continue if any 12-digit number, URL or signature is left, then prints:

- the SHA-256 of the vendor file and of the sanitised reference (the values
  for cortex_vendor_template_sha256 and cortex_reference_sha256 in locals.tf);
- the vendor module versions and template ID;
- the outer-stack resources, which this module does not deploy;
- a unified diff against the committed reference.

Exit codes: 0 identical, 1 differs, 2 cannot sanitise. Standard library only.
"""

import argparse
import difflib
import hashlib
import json
import os
import re
import sys

REFERENCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "cortex-aws-member.sanitised.json")

PLACEHOLDERS = {
    "outpost": "<PANW_OUTPOST_ACCOUNT_ID>",
    "kms": "<PANW_KMS_ACCOUNT_ID>",
    "scanner": "<PANW_SCANNER_ACCOUNT_ID>",
    "tenant": "<TENANT_ID>",
}

FORBIDDEN = [
    (re.compile(r"\d{12}"), "12-digit number"),
    (re.compile(r"https?://", re.I), "URL"),
    (re.compile(r"X-Amz-|Signature=|Expires=", re.I), "signed URL parameter"),
    (re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", re.I), "UUID (ExternalID)"),
]


class SanitiseError(Exception):
    pass


def _single_quoted_scalar(text, marker):
    """Return the value of the YAML single-quoted scalar that follows marker."""
    start = text.find(marker)
    if start < 0:
        raise SanitiseError(f"marker not found: {marker!r}")
    i = start + len(marker)
    j = i
    while True:
        k = text.find("'", j)
        if k < 0:
            raise SanitiseError("unterminated single-quoted scalar")
        if text[k + 1:k + 2] == "'":
            j = k + 2
            continue
        break
    lines = text[i:k].split("\n")
    # YAML flow folding: a line break plus surrounding whitespace becomes one
    # space; an empty line becomes a newline.
    out = lines[0].rstrip(" \t")
    pending_newlines = 0
    for line in lines[1:]:
        stripped = line.strip(" \t")
        if stripped == "":
            pending_newlines += 1
            continue
        out += ("\n" * pending_newlines) if pending_newlines else " "
        out += stripped
        pending_newlines = 0
    return out.replace("''", "'")


def _parameter_default(text, name):
    m = re.search(r"^  " + re.escape(name) + r":\n(?:    .*\n)*?    Default: '?(\d{12})'?\s*$", text, re.M)
    if not m:
        raise SanitiseError(f"no 12-digit Default for parameter {name}")
    return m.group(1)


def sanitise(text):
    """Return (sanitised member template text, metadata dict)."""
    body = _single_quoted_scalar(text, "TemplateBody: !Sub '")
    try:
        json.loads(body)
    except ValueError as exc:
        raise SanitiseError(f"member template is not JSON: {exc}") from exc

    outpost = _parameter_default(text, "OutpostAccountId")
    kms = _parameter_default(text, "KmsAccountADS")
    scanners = set(re.findall(r"arn:aws:iam::(\d{12}):role/(?:registry_scanner|scanner_of_serverless)", body))

    body = re.sub(r"-m-o-\d+", "-m-o-" + PLACEHOLDERS["tenant"], body)
    for account in scanners:
        body = body.replace(account, PLACEHOLDERS["scanner"])
    body = body.replace(outpost, PLACEHOLDERS["outpost"]).replace(kms, PLACEHOLDERS["kms"])

    for pattern, what in FORBIDDEN:
        if pattern.search(body):
            raise SanitiseError(f"{what} left in the member template after sanitising; add a placeholder rule")
    json.loads(body)

    versions = dict(re.findall(r"^        ([A-Z_]+-[a-z_]+): ([0-9.]+)\s*$", text, re.M))
    template_id = re.search(r"TemplateId: (\w+)", text)
    resources_block = text[text.index("\nResources:\n"):]
    outer = [r for r in re.findall(r"^  (\w+):\n    (?:Type|Properties|DependsOn)", resources_block, re.M)]
    return body + "\n", {
        "module_versions": versions,
        "template_id": template_id.group(1) if template_id else None,
        "outer_resources": outer,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("vendor_yml")
    parser.add_argument("--reference", default=REFERENCE)
    parser.add_argument("--write", action="store_true", help="overwrite the committed reference")
    args = parser.parse_args(argv)

    with open(args.vendor_yml, "rb") as handle:
        raw = handle.read()
    try:
        sanitised, meta = sanitise(raw.decode("utf-8"))
    except SanitiseError as exc:
        print(f"cannot sanitise: {exc}", file=sys.stderr)
        return 2

    print(f"vendor file sha256:          {hashlib.sha256(raw).hexdigest()}  (cortex_vendor_template_sha256)")
    print(f"sanitised reference sha256:  {hashlib.sha256(sanitised.encode()).hexdigest()}  (cortex_reference_sha256)")
    print(f"template id: {meta['template_id']}")
    for name, version in sorted(meta["module_versions"].items()):
        print(f"module {name} {version}")
    print("outer-stack resources (not deployed): " + ", ".join(meta["outer_resources"]))

    try:
        with open(args.reference, encoding="utf-8") as handle:
            committed = handle.read()
    except FileNotFoundError:
        committed = ""

    if args.write:
        with open(args.reference, "w", encoding="utf-8") as handle:
            handle.write(sanitised)
        print(f"wrote {args.reference}")

    if committed == sanitised:
        print("member template: identical to the committed reference")
        return 0

    pretty = lambda s: json.dumps(json.loads(s), indent=2, sort_keys=True).splitlines() if s else []
    diff = difflib.unified_diff(pretty(committed), pretty(sanitised), "committed", "new", lineterm="")
    print("member template differs from the committed reference:")
    print("\n".join(diff))
    return 1


if __name__ == "__main__":
    sys.exit(main())
