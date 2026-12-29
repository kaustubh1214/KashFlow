"""Uses the real APK on an emulated phone, the way a person would.

It allows SMS, receives made-up bank messages, also while the app is closed,
then makes a throwaway account on the live backend, asks the AI, and deletes
the account again. Pictures go to phone/out. See .github/workflows/phone.yml.
"""

import re
import secrets
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

APP = "app.kashflow"
OUT = Path(__file__).parent / "out"
OUT.mkdir(exist_ok=True)
pictures = 0


def host(command):
    return subprocess.run(
        command, shell=True, capture_output=True, text=True, timeout=30
    ).stdout.strip()


def adb(*args, binary=False, check=True):
    """Runs adb. A busy emulator can drop off for a moment, so it tries again."""
    until = time.time() + 90
    while True:
        try:
            done = subprocess.run(["adb", *args], capture_output=True, timeout=60)
            error = done.stderr.decode(errors="replace")
        except subprocess.TimeoutExpired:
            done, error = None, "device offline: no answer in 60 seconds"
        lost = any(w in error for w in ("offline", "not found", "no devices", "closed"))
        if done and not lost:
            break
        if time.time() > until:
            raise SystemExit(
                f"Error: the emulator is gone at adb {args[:3]}: {error[:200]}\n"
                f"Error: processes: {host('pgrep -a qemu | cut -c1-200')}\n"
                f"Error: memory: {host('free -m | tail -2')}\n"
                f"Error: kernel: {host('sudo dmesg | tail -4')}"
            )
        print("the emulator dropped off, trying again", flush=True)
        host("adb reconnect offline")
        time.sleep(3)
    if check and done.returncode:
        raise SystemExit(f"Error: adb {args[:3]}: {error[:300]}")
    return done.stdout if binary else done.stdout.decode(errors="replace")


def shell(command, check=False):
    return adb("shell", command, check=check)


def picture(name):
    global pictures
    pictures += 1
    data = adb("exec-out", "screencap", "-p", binary=True)
    (OUT / f"{pictures:02}-{name}.png").write_bytes(data)


def nodes():
    """Everything on screen with a text, and where it is."""
    shell("uiautomator dump /sdcard/ui.xml")
    text = shell("cat /sdcard/ui.xml")
    found = []
    try:
        tree = ET.fromstring(text[text.index("<") :])
    except (ET.ParseError, ValueError):
        return found
    for node in tree.iter("node"):
        label = node.get("text") or node.get("content-desc") or node.get("hint") or ""
        box = [int(n) for n in re.findall(r"\d+", node.get("bounds", ""))]
        if label and len(box) == 4 and box[2] > box[0] and box[3] > box[1]:
            found.append((label, box))
    return found


def find(text, seconds=25, scroll=False):
    until = time.time() + seconds
    while time.time() < until:
        seen = nodes()
        exact = [n for n in seen if n[0].strip() == text]
        part = [n for n in seen if text.lower() in n[0].lower()]
        if exact or part:
            return (exact or part)[-1]
        if scroll:
            shell("input swipe 540 1600 540 900 300")
        time.sleep(0.7)
    picture("missing")
    crash = adb("logcat", "-d", "-b", "crash", check=False)[-1500:]
    raise SystemExit(
        f"Error: '{text}' did not appear.\nError: on screen: "
        f"{[n[0][:60] for n in nodes()]}\nError: {crash}"
    )


def tap(text, **options):
    _, (left, top, right, bottom) = find(text, **options)
    shell(f"input tap {(left + right) // 2} {(top + bottom) // 2}")
    time.sleep(1)


def write(field, value):
    tap(field)
    shell(f"input text {value}")


def packed(text):
    """The 7-bit packing SMS use."""
    bits = sum(ord(c) << (7 * i) for i, c in enumerate(text))
    return bits.to_bytes((len(text) * 7 + 7) // 8, "little")


def receive_sms(sender, text):
    """A sender such as VM-HDFCBK-S needs a raw SMS: numbers only otherwise."""
    name = packed(sender)
    now = datetime.now(timezone.utc)
    stamp = "".join(v[::-1] for v in now.strftime("%y %m %d %H %M %S").split())
    pdu = (
        f"0004{(len(sender) * 7 + 3) // 4:02X}D0{name.hex()}0000{stamp}00"
        f"{len(text):02X}{packed(text).hex()}"
    )
    reply = adb("emu", "sms", "pdu", pdu)
    if "OK" not in reply:
        raise SystemExit(f"Error: the phone refused the SMS: {reply}")


def paid(to, rupees, ref):
    receive_sms(
        "VM-HDFCBK-S",
        f"Sent Rs.{rupees}\nFrom HDFC Bank A/C *1001\nTo {to}@ybl\n"
        f"On 30/12/26\nRef {ref}",
    )


def open_app():
    shell(f"am start -W -n {APP}/.MainActivity", check=True)


def step(text):
    print("ok:", text, flush=True)


# A phone that has just started is still busy with its own things.
time.sleep(40)
shell("settings put secure show_ime_with_hard_keyboard 0")
shell("settings put global heads_up_notifications_enabled 0")
adb("install", "-r", sys.argv[1])
paid("swiggy", "240.00", "634512345001")
time.sleep(4)

# The animated start.
subprocess.Popen(["adb", "shell", f"am start -n {APP}/.MainActivity"])
for _ in range(5):
    picture("start")
    time.sleep(0.3)

find("Stop typing your expenses", seconds=60)
picture("welcome")
tap("Set up tracking")
tap("Allow bank SMS")
picture("android-asks")
tap("Allow")
find("Connect your UPI apps")
find("Added 1 payment")
picture("imported")
step("the SMS from before the app was installed is imported")

tap("Open notification access")
time.sleep(3)
picture("android-notification-access")
shell(f"cmd notification allow_listener {APP}/{APP}.PaymentNotificationListener")
shell("input keyevent KEYCODE_BACK")
find("UPI apps are connected")
step("notification access is noticed when coming back")
tap("Continue")
picture("backup-offer")
tap("Use without an account")
find("swiggy")
picture("home")

paid("bigbasket", "1284.50", "634512345002")
find("1,284.50")
step("a payment appears while the app is open")

receive_sms("VM-HDFCBK-S", "482913 is SECRET OTP for txn of INR 5,000.00 at AMAZON.")
shell("input keyevent KEYCODE_HOME")
time.sleep(2)
shell(f"am kill {APP}")
time.sleep(1)
if shell(f"pidof {APP}").strip():
    raise SystemExit("Error: the app is still running, so this proves nothing")
paid("irctc", "945.00", "634512345003")
time.sleep(6)
open_app()
find("945")
if any("5,000" in label for label, _ in nodes()):
    raise SystemExit("Error: an OTP was saved as a payment")
picture("after-being-closed")
step("a payment made while the app was closed is there, the OTP is not")

email, password = f"phonetest-{secrets.token_hex(6)}@example.com", secrets.token_hex(8)
tap("Settings")
tap("Create account")
write("Email", email)
write("Password", password)
picture("sign-up")
tap("Create account")
find("Save your recovery code", seconds=40)
picture("recovery-code")
tap("I saved it")
try:
    find("Backed up today", seconds=40)
    picture("backed-up")
    step("account and backup work with the live server")
    shell("input keyevent KEYCODE_BACK")
    tap("Insights")
    picture("insights")
    tap("Ask about your spending")
    tap("Turn on AI answers")
    tap("Where did most")
    find("945", seconds=70)
    picture("ai-answer")
    step("the AI answers from the phone's own figures")
finally:
    # Back to the main screen, whichever page the app is on.
    for _ in range(4):
        if any(label == "Home" or label.startswith("Home\n") for label, _ in nodes()):
            break
        shell("input keyevent KEYCODE_BACK")
        time.sleep(1)
    tap("Home")
    tap("Settings")
    tap("Delete my account", scroll=True)
    write("Password", password)
    tap("Delete my account")
    find("Keep a backup", seconds=40)
    step("the account is deleted, and the payments stay")

shell("input keyevent KEYCODE_BACK")
tap("Payments")
find("irctc")
picture("payments")
crash = adb("logcat", "-d", "-b", "crash")
errors = [x for x in adb("logcat", "-d", "flutter:E", "*:S").splitlines() if " E " in x]
if APP in crash or errors:
    raise SystemExit(f"Error: {crash[-1500:]}\nError: {errors[:20]}")
step("no crash and no error in the log")
