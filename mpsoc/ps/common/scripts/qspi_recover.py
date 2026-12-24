#!/usr/bin/env python3
"""Drive the KR260 serial console through the QSPI flash recovery flow."""

import argparse
import os
import sys
import termios
import time

import pexpect
from pexpect import fdpexpect

PROMPT_RE = r"[#$] $"
LOGIN_RE = r"login: ?"
BOOTMENU_RE = r"(?i)boot menu|bootmenu|please choose"

RECOVER_CMD = (
    "(mkdir -p /mnt /tmp/qspi && "
    "MTD=$(sed -n 's/^\\(mtd[0-9]*\\):.*\"Image A (FSBL, PMU, ATF, U-Boot)\".*/\\1/p' /proc/mtd | head -n1) && "
    "test -n \"$MTD\" && echo IMAGE_A=$MTD && "
    "ROOT=$(sed -n 's/.*root=\\([^ ]*\\).*/\\1/p' /proc/cmdline | tail -n1) && "
    "BOOTDEV=${ROOT%?}1 && echo BOOTDEV=$BOOTDEV && "
    "mount \"$BOOTDEV\" /mnt && "
    "cp /mnt/flash_unlock /mnt/flashcp /tmp/qspi/ && "
    "chmod +x /tmp/qspi/flash_unlock /tmp/qspi/flashcp && "
    "/tmp/qspi/flash_unlock -u /dev/$MTD && "
    "/tmp/qspi/flashcp -v /mnt/boot.bin /dev/$MTD && "
    "cp /mnt/system.dtb.new /mnt/system.dtb && "
    "rm -f /mnt/boot.bin /mnt/flash_unlock /mnt/flashcp /mnt/system.dtb.new && "
    "sync && umount /mnt) && echo MPSOC_''QSPI_OK || echo MPSOC_''QSPI_FAIL"
)
PL_CHECK_CMD = (
    "(test -d /proc/device-tree/pl-bus && "
    "! grep -q disabled /proc/device-tree/pl-bus/status 2>/dev/null && "
    "echo MPSOC_''PL_OK) || echo MPSOC_''PL_MISSING"
)


class SerialError(RuntimeError):
    pass


def open_serial(dev, logfile):
    try:
        fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    except OSError as exc:
        raise SerialError("cannot open serial device %s: %s" % (dev, exc)) from exc
    try:
        attrs = termios.tcgetattr(fd)
        iflag, oflag, cflag, lflag, _ispeed, _ospeed, cc = attrs
        iflag &= ~(
            termios.IGNBRK | termios.BRKINT | termios.PARMRK | termios.ISTRIP |
            termios.INLCR | termios.IGNCR | termios.ICRNL | termios.IXON |
            termios.IXOFF | termios.IXANY
        )
        oflag &= ~termios.OPOST
        lflag &= ~(termios.ECHO | termios.ECHONL | termios.ICANON | termios.ISIG | termios.IEXTEN)
        cflag &= ~(termios.CSIZE | termios.PARENB | termios.CSTOPB | termios.CRTSCTS)
        cflag |= termios.CS8 | termios.CREAD | termios.CLOCAL
        cc[termios.VMIN] = 0
        cc[termios.VTIME] = 0
        attrs = [iflag, oflag, cflag, lflag, termios.B115200, termios.B115200, cc]
        termios.tcsetattr(fd, termios.TCSANOW, attrs)
    except Exception:
        os.close(fd)
        raise
    child = fdpexpect.fdspawn(fd, encoding="utf-8", codec_errors="replace", timeout=1)
    child.delaybeforesend = 0.05
    if logfile:
        child.logfile_read = open(logfile, "w", encoding="utf-8", errors="replace")
    return fd, child


def expect_login(child, timeout, allow_probe=True):
    deadline = time.time() + timeout
    probe_sent = not allow_probe
    patterns = [LOGIN_RE, BOOTMENU_RE]
    while time.time() < deadline:
        remaining = max(0.1, deadline - time.time())
        if not probe_sent:
            wait = min(10.0, remaining)
        else:
            wait = min(5.0, remaining)
        try:
            idx = child.expect(patterns, timeout=wait)
        except pexpect.TIMEOUT:
            if not probe_sent:
                child.send("\r")
                probe_sent = True
            continue
        if idx == 0:
            return
        child.sendline("1")
    raise SerialError("timed out waiting for Linux login prompt")


def login_root(child):
    child.sendline("root")
    idx = child.expect([PROMPT_RE, r"(?i)password:"], timeout=20)
    if idx != 0:
        raise SerialError("root login requested a password")
    child.sendline("echo MPSOC_''SHELL_READY")
    child.expect(r"MPSOC_SHELL_READY", timeout=15)
    child.expect(PROMPT_RE, timeout=10)


def run(logfile, serial_dev, timeout):
    fd = None
    child = None
    try:
        fd, child = open_serial(serial_dev, logfile)
        print("Waiting for rescue Linux login prompt on %s..." % serial_dev, flush=True)
        expect_login(child, timeout=min(timeout, 120), allow_probe=True)
        login_root(child)

        print("Logged in. Unlocking QSPI and writing boot.bin (this can take a while)...", flush=True)
        child.sendline(RECOVER_CMD)
        idx = child.expect([r"MPSOC_QSPI_OK", r"MPSOC_QSPI_FAIL"], timeout=timeout)
        if idx != 0:
            raise SerialError("QSPI unlock/write failed on the board")

        print("QSPI update complete. Rebooting (power-cycle the board if the old firmware hangs at reboot)...", flush=True)
        child.sendline("sync; reboot")
        expect_login(child, timeout=timeout, allow_probe=False)
        login_root(child)

        print("Board rebooted with the new firmware. Checking PL device tree...", flush=True)
        child.sendline(PL_CHECK_CMD)
        idx = child.expect([r"MPSOC_PL_OK", r"MPSOC_PL_MISSING"], timeout=20)
        if idx != 0:
            raise SerialError("Linux booted, but the PL device tree is missing")

        print("SUCCESS: QSPI updated and Linux booted with the PL device tree enabled.", flush=True)
    except (pexpect.ExceptionPexpect, SerialError) as exc:
        print("ERROR: %s" % exc, file=sys.stderr)
        print("Serial transcript: %s" % logfile, file=sys.stderr)
        raise
    finally:
        if child is not None:
            try:
                child.close(force=True)
            except Exception:
                pass
        if fd is not None:
            try:
                os.close(fd)
            except Exception:
                pass


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial", required=True)
    parser.add_argument("--timeout", type=int, default=240)
    parser.add_argument("--logfile", default="/tmp/mpsoc_kr260_provision.log")
    args = parser.parse_args()
    try:
        run(args.logfile, args.serial, args.timeout)
    except Exception:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
