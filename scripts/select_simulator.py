"""Choose an available iPhone from xcrun simctl list --json."""
import json
import re
import sys


def ios_version(identifier, runtime):
    # Use Xcode's version first. Device-specific identifiers can end in
    # hardware tags like "-iPhone19-1", which are not version components.
    version = runtime.get("version")
    if isinstance(version, str) and re.fullmatch(r"[0-9]+(?:\.[0-9]+)*", version):
        return tuple(map(int, version.split(".")))
    match = re.search(r"\.iOS-([0-9]+(?:-[0-9]+)*)(?=-|$)", identifier)
    return tuple(map(int, match[1].split("-"))) if match else ()


def select_iphone(inventory):
    runtimes = {r["identifier"]: r for r in inventory.get("runtimes", []) if "identifier" in r}
    choices = []
    for identifier, devices in inventory["devices"].items():
        runtime = runtimes.get(identifier, {})
        if ".iOS-" not in identifier or not runtime.get("isAvailable", True):
            continue
        version = ios_version(identifier, runtime)
        if version < (17,):
            continue
        for phone in devices:
            name = phone.get("name", "")
            if not name.startswith("iPhone") or not phone.get("isAvailable", True) or not phone.get("udid"):
                continue
            running = phone.get("state") == "Booted"
            choices.append((running, version, name == "iPhone 18 Pro", name.endswith(" Pro"), name, phone["udid"]))
    if not choices:
        sys.exit("No available iPhone with iOS 17 or later. Check Xcode's installed Simulator runtimes.")
    running, version, _, _, name, udid = max(choices)
    print(name, "iOS", ".".join(map(str, version)), "(booted)" if running else "", file=sys.stderr)
    return udid


if __name__ == "__main__":
    print(select_iphone(json.load(sys.stdin)))
